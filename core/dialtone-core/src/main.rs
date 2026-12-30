//! dialtone-core: Serein's Discord core (client-core, discord-api, discord-gateway and the
//! desktop app's connection loop) without its window. The Skype window runs it and talks
//! to it in JSON, one object a line: commands on stdin, events on stdout. Logs go to stderr.
//!
//! Commands ({"cmd": ...}):
//!   restore                         sign in with the saved session, if there is one
//!   login {login, password}         email (or phone) and password
//!   mfa {method: totp|sms|backup, code}
//!   sms                             send the SMS code of the pending sign-in
//!   qr_start / qr_stop              sign in by scanning a QR code with Discord on a phone
//!   logout                          forget the saved session and disconnect
//!   history {channel, before?}      a page of older messages (newest page without `before`)
//!   send {channel, text, nonce?}
//!   typing {channel}
//!   read {channel, message}
//!   forum {channel, more?} / new_post {channel, title, text, tags} / new_thread {channel, name, message?}
//!   stickers / open_dm {user}
//!   pins {channel, before?} / pin {channel, message, pinned} / leave_server {server}
//!   audio {refresh?, input?, output?, camera?, input_percent?, output_percent?, profile?, meter?}
//!   unread {channel, message}       that message and what follows count as not read
//!   rename_contact {user, name} / rename_group {channel, name}
//!   block {user, blocked} / remove_friend {user}
//!
//! Events ({"event": ...}):
//!   signed_out {reason?}            no session: show the sign-in window
//!   mfa {totp, sms, backup}         the password was right; a second step is needed
//!   captcha                         Discord wants a captcha: its window is open
//!   captcha_done                    it was passed; the sign-in goes on
//!   login_failed {message}
//!   qr {url} / qr_scanned {name?, avatar?} / qr_stopped {message}
//!   connecting / ready {user, conversations, features} / disconnected / resumed
//!   friends {friends, blocked}      presence {updates}
//!   message {message}               message.quiet: it is not to ring or pop up (muted in Discord, sent
//!                                   silently, a blocked person); message.named: on a server, it names you
//!   message_update {...} / message_delete {channel, id}
//!   history {channel, older, messages}
//!   send_result {nonce, ok, message?, error?}
//!   typing {channel, user}
//!   threads {parents} / forum {channel, more, tags, posts, ...} / thread_created {parent, id?, name?, error?}
//!   stickers {sets, anywhere}
//!   pins {channel, hits, more?, error?} / pinned {channel, message, pinned, ok, error?}
//!   leave_failed {server, error}    (a server left just goes from "servers")
//!   audio {inputs, outputs, cameras, ..., meter: true} / audio_level {level: dB, or null when not listening}

mod app_settings;
mod cache;
mod connection;
mod game_activity;
mod gpu_video;
mod screen;
mod voice;
mod watch;
mod spotify;
mod toggle_setting;
mod uploads;

use client_core::{Command, Event, auth::SessionSecret};
use discord_api::login::{LoginApi, MfaChallenge, MfaMethod, Step};
use discord_api::proxy::ApiProxy;
use eframe::egui;
use model::{Id, Message, Patch, User};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::io::Write;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::sync::{Notify, mpsc, watch as tokio_watch};

/// Discord's epoch, for the time inside an id.
const DISCORD_EPOCH_MS: u64 = 1_420_070_400_000;

/// What this core can do that earlier ones couldn't: the window shows the menu items that need it.
const FEATURES: &[&str] = &["unread", "rename_contact", "rename_group", "block", "remove_friend", "pins", "leave_server"];

/// Where pictures of a call go for the window: /dev/shm/dialtone-video-<user id>/<kind>-<id>.jpg,
/// one file per picture source, replaced as new pictures come (at most 15 a second).
fn video_folder() -> std::path::PathBuf {
	let uid = std::fs::metadata("/proc/self").map(|m| { use std::os::unix::fs::MetadataExt; m.uid() }).unwrap_or(0);
	std::path::PathBuf::from(format!("/dev/shm/dialtone-video-{uid}"))
}

/// Packed RGB of a decoded picture, every `step`-th pixel (to keep the picture small).
fn picture_rgb(picture: &platform::video::Picture<&[u8]>, step: usize) -> (u32, u32, Vec<u8>) {
	use platform::video::Layout;
	let (w, h) = (picture.width as usize, picture.height as usize);
	let (ow, oh) = (w / step, h / step);
	let data = picture.data;
	let mut rgb = Vec::with_capacity(ow * oh * 3);
	let luma = w * h;
	for oy in 0..oh {
		let y = oy * step;
		for ox in 0..ow {
			let x = ox * step;
			let (r, g, b) = match picture.layout {
				Layout::Rgba => {
					let i = (y * w + x) * 4;
					(data[i], data[i + 1], data[i + 2])
				}
				Layout::Nv12 | Layout::I420 => {
					let yy = data[y * w + x] as f32 - 16.0;
					let (cw, ci) = (w.div_ceil(2), (y / 2) * w.div_ceil(2) + x / 2);
					let (u, v) = if picture.layout == Layout::Nv12 {
						(data[luma + ci * 2] as f32, data[luma + ci * 2 + 1] as f32)
					} else {
						let chroma = cw * h.div_ceil(2);
						(data[luma + ci] as f32, data[luma + chroma + ci] as f32)
					};
					let (u, v) = (u - 128.0, v - 128.0);
					let c = 1.164 * yy;
					let clamp = |value: f32| value.clamp(0.0, 255.0) as u8;
					(clamp(c + 1.596 * v), clamp(c - 0.392 * u - 0.813 * v), clamp(c + 2.017 * u))
				}
			};
			rgb.extend_from_slice(&[r, g, b]);
		}
	}
	(ow as u32, oh as u32, rgb)
}

/// The call's pictures written for the window, each source no more often than 15 a second.
fn picture_tap() -> voice::PictureTap {
	let folder = video_folder();
	let _ = std::fs::remove_dir_all(&folder);
	let _ = std::fs::create_dir_all(&folder);
	let last: std::sync::Mutex<BTreeMap<String, (std::time::Instant, u64)>> = Default::default();
	Arc::new(move |tapped: voice::Tapped<'_>| {
		let (kind, user, limit) = match &tapped {
			voice::Tapped::Picture { user, stream: false, .. } => ("camera", user.to_string(), 640),
			voice::Tapped::Picture { user, stream: true, .. } => ("stream", user.to_string(), 1280),
			voice::Tapped::OwnCamera { .. } => ("self", "self".to_owned(), 640),
		};
		let key = format!("{kind}-{user}");
		let n = {
			let Ok(mut last) = last.lock() else { return };
			let entry = last.entry(key.clone()).or_insert((std::time::Instant::now() - std::time::Duration::from_secs(1), 0));
			if entry.0.elapsed() < std::time::Duration::from_millis(66) {
				return;
			}
			entry.0 = std::time::Instant::now();
			entry.1 += 1;
			entry.1
		};
		let (width, height, rgb) = match tapped {
			voice::Tapped::Picture { picture, .. } => {
				let step = (picture.width as usize).div_ceil(limit).max(1);
				picture_rgb(picture, step)
			}
			voice::Tapped::OwnCamera { width, height, rgb } => (width, height, rgb.to_vec()),
		};
		if width == 0 || height == 0 || rgb.len() < (width * height * 3) as usize {
			return;
		}
		let mut jpeg = Vec::new();
		let encoded = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 72)
			.encode(&rgb, width, height, image::ExtendedColorType::Rgb8);
		if encoded.is_err() {
			return;
		}
		let target = folder.join(format!("{key}.jpg"));
		let temporary = folder.join(format!("{key}.tmp"));
		if std::fs::write(&temporary, &jpeg).is_ok() && std::fs::rename(&temporary, &target).is_ok() {
			out(json!({"event": "frame", "kind": kind, "user": user, "n": n, "path": target.to_string_lossy()}));
		}
	})
}

/// A picture file as Discord's avatar: a square PNG data URI, small enough for its limit.
fn avatar_data_uri(path: &std::path::Path) -> Option<String> {
	use base64::Engine;
	let picture = image::ImageReader::open(path).ok()?.with_guessed_format().ok()?.decode().ok()?;
	// the middle square
	let side = picture.width().min(picture.height());
	let square = picture.crop_imm((picture.width() - side) / 2, (picture.height() - side) / 2, side, side);
	for size in [512u32, 384, 256, 192, 128] {
		let scaled = square.resize_exact(size.min(side), size.min(side), image::imageops::FilterType::Lanczos3);
		let mut png = Vec::new();
		scaled.write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png).ok()?;
		let uri = format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(&png));
		if model::valid_avatar_uri(&uri) {
			return Some(uri);
		}
	}
	None
}

/// The nonce a request names, or a snowflake of now, as Discord's own clients make nonces.
fn request_nonce(request: &Value) -> String {
	request["nonce"].as_str().map(str::to_owned).unwrap_or_else(|| {
		(((std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_millis() as u64)
			.saturating_sub(DISCORD_EPOCH_MS))
			<< 22)
			.to_string()
	})
}

fn out(value: Value) {
	let mut stdout = std::io::stdout().lock();
	let _ = writeln!(stdout, "{value}");
	let _ = stdout.flush();
}

fn log(text: impl AsRef<str>) {
	eprintln!("dialtone-core: {}", text.as_ref());
}

fn id(value: Id) -> String {
	value.0.to_string()
}

fn parse_id(value: &Value) -> Option<Id> {
	match value {
		Value::String(text) => text.parse().ok().map(Id),
		Value::Number(number) => number.as_u64().map(Id),
		_ => None,
	}
}

fn time_of(value: Id) -> u64 {
	(value.0 >> 22) + DISCORD_EPOCH_MS
}

fn avatar_url(user: &User) -> Option<String> {
	user.avatar.as_ref().map(|hash| {
		let kind = if hash.starts_with("a_") { "gif" } else { "png" };
		format!("https://cdn.discordapp.com/avatars/{}/{}.{}?size=128", user.id.0, hash, kind)
	})
}

fn user_json(user: &User) -> Value {
	json!({
		"id": id(user.id),
		"name": user.name,
		"username": user.username.as_deref(),
		"avatar": avatar_url(user),
	})
}

/// Link previews: the site, the title, a few words and its picture.
fn embeds_json(embeds: &[model::Embed]) -> Vec<Value> {
	embeds
		.iter()
		.take(3)
		.map(|embed| {
			let picture = embed.image.as_ref().or(embed.thumbnail.as_ref());
			json!({
				"kind": embed.kind,
				"url": embed.url,
				"title": embed.title,
				"description": embed.description.as_ref().map(|text| text.chars().take(300).collect::<String>()),
				"provider": embed.provider.as_ref().map(|p| p.name.clone()),
				"author": embed.author.as_ref().map(|a| a.name.clone()),
				"color": embed.color.map(|color| format!("#{color:06x}")),
				"image": picture.and_then(|m| m.proxy_url.clone().or(m.url.clone())),
				"width": picture.map(|m| m.width),
				"height": picture.map(|m| m.height),
				"video": embed.video.is_some(),
			})
		})
		.collect()
}

/// A sticker. Formats: 1 PNG, 2 APNG, 3 Lottie (no picture the window can draw), 4 GIF.
fn sticker_json(sticker: &model::Sticker) -> Value {
	let picture = match sticker.format_type {
		1 | 2 => Some(format!("https://media.discordapp.net/stickers/{}.png?size=160", sticker.id.0)),
		4 => Some(format!("https://media.discordapp.net/stickers/{}.gif?size=160", sticker.id.0)),
		_ => None,
	};
	json!({"id": id(sticker.id), "name": sticker.name, "format": sticker.format_type, "url": picture, "guild": sticker.guild_id.map(id)})
}

fn attachments_json(attachments: &[model::Attachment]) -> Vec<Value> {
	attachments
		.iter()
		.map(|attachment| {
			json!({
				"id": id(attachment.id),
				"filename": attachment.filename,
				"type": attachment.content_type,
				"size": attachment.size,
				"url": attachment.media.url,
				"width": attachment.media.width,
				"height": attachment.media.height,
			})
		})
		.collect()
}

fn message_json(message: &Message) -> Value {
	let attachments = attachments_json(&message.attachments);
	json!({
		"id": id(message.id),
		"channel": id(message.channel),
		"author": user_json(&message.author),
		"text": message.content,
		"time": time_of(message.id),
		"edited": message.edited,
		"kind": message.kind,
		"reply_to": message.reply_to.map(id),
		"nonce": message.nonce,
		"attachments": attachments,
		// who it names: for the highlight of messages that mention you
		"mentions": message.mentions.iter().map(|user| id(user.id)).collect::<Vec<_>>(),
		"mention_roles": message.mention_roles.iter().map(|role| id(*role)).collect::<Vec<_>>(),
		"mention_everyone": message.mention_everyone,
		"author_roles": message.author_roles.iter().map(|role| id(*role)).collect::<Vec<_>>(),
		"author_nick": message.author_nick,
		"system": message.system_summary(),
		// link previews: the site, the title, a few words and its picture
		"embeds": if message.embeds_suppressed { Vec::new() } else { embeds_json(&message.embeds) },
		"stickers": message.sticker_items.iter().map(sticker_json).collect::<Vec<_>>(),
		// a thread hangs off this message (it has the message's own id)
		"thread": message.flags & model::HAS_THREAD != 0,
		"reactions": message.reactions.as_ref().map(|reactions| reactions.iter().map(|reaction| json!({
			"emoji": reaction.emoji.name,
			"custom": reaction.emoji.id.map(id),
			"count": reaction.count,
			"me": reaction.me,
		})).collect::<Vec<_>>()).unwrap_or_default(),
	})
}

/// The code as an SVG picture, black squares on white with a quiet zone of 4.
fn qr_svg(text: &str) -> Option<String> {
	let code = qrcodegen::QrCode::encode_text(text, qrcodegen::QrCodeEcc::Medium).ok()?;
	let size = code.size();
	let border = 4;
	let mut path = String::new();
	for y in 0..size {
		for x in 0..size {
			if code.get_module(x, y) {
				path.push_str(&format!("M{},{}h1v1h-1z", x + border, y + border));
			}
		}
	}
	let full = size + 2 * border;
	Some(format!(
		"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {full} {full}\" shape-rendering=\"crispEdges\"><rect width=\"100%\" height=\"100%\" fill=\"#fff\"/><path d=\"{path}\" fill=\"#000\"/></svg>"
	))
}

/// Whether `user` may see `channel`. Without the data to tell (roles not sent), the channel
/// shows: better one too many than one missing.
fn can_view(permissions: &client_core::permissions::Permissions, user: Id, channel: &model::Channel) -> bool {
	channel_bits(permissions, user, channel).is_none_or(|bits| bits & model::permissions::VIEW_CHANNEL != 0)
}

/// What `user` may do in a server's `channel`, worked out as Discord does: the owner may do
/// all; else the @everyone role and the member's roles, Administrator allowing all, then the
/// channel's overwrites for @everyone, for the member's roles, and for the member. None
/// without the data to tell.
fn channel_bits(permissions: &client_core::permissions::Permissions, user: Id, channel: &model::Channel) -> Option<u128> {
	use model::permissions::ADMINISTRATOR;
	let guild_id = channel.guild?;
	let guild = permissions.guilds.get(&guild_id)?;
	if guild.owner == Some(user) {
		return Some(u128::MAX);
	}
	let roles = guild.roles.as_deref()?;
	let member_roles: &[Id] = guild.member.as_ref().map_or(&[], |member| member.roles.as_slice());
	let mut bits = roles.iter().find(|role| role.id == guild_id).map_or(0, |role| role.bits);
	for role in roles.iter().filter(|role| member_roles.contains(&role.id)) {
		bits |= role.bits;
	}
	if bits & ADMINISTRATOR != 0 {
		return Some(u128::MAX);
	}
	let overwrites = permissions.channels.get(&channel.id).and_then(|c| c.overwrites.as_deref()).unwrap_or(&[]);
	if let Some(everyone) = overwrites.iter().find(|o| o.id == guild_id) {
		bits = (bits & !everyone.deny) | everyone.allow;
	}
	let (mut allow, mut deny) = (0, 0);
	for overwrite in overwrites.iter().filter(|o| o.kind == 0 && member_roles.contains(&o.id)) {
		allow |= overwrite.allow;
		deny |= overwrite.deny;
	}
	bits = (bits & !deny) | allow;
	if let Some(own) = overwrites.iter().find(|o| o.kind == 1 && o.id == user) {
		bits = (bits & !own.deny) | own.allow;
	}
	Some(bits)
}

/// The servers, each with its channels in their categories, in Discord's order; only the
/// channels this account can see. Kinds: 0 text, 2 voice, 5 announcement, 13 stage, 15 forum, 16 media.
fn servers_json(guilds: &[model::Guild], channels: &[model::Channel], permissions: &client_core::permissions::Permissions, user: Id) -> Vec<Value> {
	guilds
		.iter()
		.map(|guild| {
			let mut own: Vec<&model::Channel> = channels.iter().filter(|channel| channel.guild == Some(guild.id)).collect();
			own.sort_by_key(|channel| (channel.position, channel.id.0));
			let categories: Vec<&model::Channel> = own.iter().copied().filter(|channel| channel.kind == 4).collect();
			let shown = |channel: &&model::Channel| {
				matches!(channel.kind, 0 | 2 | 5 | 13 | 15 | 16) && can_view(permissions, user, channel)
			};
			let entry = |channel: &model::Channel| {
				let bits = channel_bits(permissions, user, channel);
				json!({
					"id": id(channel.id),
					"name": channel.name,
					"kind": channel.kind,
					"can_pin": bits.is_some_and(|bits| bits & model::permissions::PIN_MESSAGES != 0),
					// another server's stickers may be sent here
					"other_stickers": bits.is_none_or(|bits| bits & model::permissions::USE_EXTERNAL_STICKERS != 0),
				})
			};
			let mut groups = Vec::new();
			// channels outside any category come first, as Discord lists them
			let loose: Vec<Value> = own.iter().filter(|c| c.parent_id.is_none() && shown(c)).map(|c| entry(c)).collect();
			if !loose.is_empty() {
				groups.push(json!({"id": "", "name": "", "channels": loose}));
			}
			for category in categories {
				let inside: Vec<Value> = own
					.iter()
					.filter(|c| c.parent_id == Some(category.id) && shown(c))
					.map(|c| entry(c))
					.collect();
				if !inside.is_empty() {
					groups.push(json!({"id": id(category.id), "name": category.name, "channels": inside}));
				}
			}
			json!({
				"id": id(guild.id),
				"name": guild.name,
				"icon": guild.icon.as_ref().map(|hash| format!("https://cdn.discordapp.com/icons/{}/{}.png?size=64", guild.id.0, hash)),
				"categories": groups,
				// (its owner would have to give it to someone else first)
				"can_leave": permissions.guilds.get(&guild.id).and_then(|g| g.owner).is_some_and(|owner| owner != user),
				// coloured roles, highest first: a member's name takes the first of theirs
				"roles": permissions.guilds.get(&guild.id).and_then(|g| g.roles.as_ref()).map(|roles| {
					let mut coloured: Vec<&model::permissions::Role> = roles.iter().filter(|role| role.color != 0).collect();
					coloured.sort_by_key(|role| std::cmp::Reverse(role.position));
					coloured.iter().map(|role| json!([id(role.id), format!("#{:06x}", role.color), role.name])).collect::<Vec<_>>()
				}).unwrap_or_default(),
			})
		})
		.collect()
}

/// The private conversations (direct messages and groups) of READY, newest first.
fn conversations_json(channels: &[model::Channel]) -> Vec<Value> {
	let mut private: Vec<&model::Channel> = channels.iter().filter(|channel| matches!(channel.kind, 1 | 3)).collect();
	private.sort_by_key(|channel| std::cmp::Reverse(channel.last_message.map_or(0, |message| message.0)));
	private
		.into_iter()
		.map(|channel| {
			json!({
				"id": id(channel.id),
				"kind": if channel.kind == 1 { "direct" } else { "group" },
				"name": channel.name,
				"recipients": channel.recipients.iter().map(user_json).collect::<Vec<_>>(),
				"last_message": channel.last_message.map(id),
				"last_time": channel.last_message.map(time_of),
			})
		})
		.collect()
}

fn patch_text(patch: &Patch<String>) -> Option<Value> {
	match patch {
		Patch::Value(text) => Some(Value::String(text.clone())),
		Patch::Null => Some(Value::Null),
		Patch::Absent => None,
	}
}

/// What the window hears of one core event; most are left out for now.
fn translate(event: &Event) {
	// the account's snapshot: READY, or the Startup this version of Serein makes of it
	if let Some((user, guilds, channels)) = event.ready_navigation() {
		// what this account may see: the Startup carries it worked out, a READY as a snapshot
		let mut fallback = client_core::permissions::Permissions::default();
		let permissions = match event {
			Event::Startup(startup) => startup.permission_state(),
			Event::Ready { permissions, .. } => {
				let _ = fallback.replace(permissions.clone());
				&fallback
			}
			_ => &fallback,
		};
		out(json!({
			"event": "ready",
			"user": user_json(user),
			"conversations": conversations_json(channels),
			"servers": servers_json(guilds, channels, permissions, user.id),
			"features": FEATURES,
		}));
		return;
	}
	match event {
		// (Event::Message: once the client state has seen it, see report_message)
		Event::Patch(patch) => {
			let mut update = json!({"event": "message_update", "id": id(patch.id), "channel": id(patch.channel)});
			if let Some(text) = patch_text(&patch.content) {
				update["text"] = text;
			}
			// previews usually come a moment after their message
			match &patch.embeds {
				Patch::Value(embeds) => update["embeds"] = json!(embeds_json(embeds)),
				Patch::Null => update["embeds"] = json!([]),
				Patch::Absent => {}
			}
			if matches!(patch.embeds_suppressed, Patch::Value(true)) {
				update["embeds"] = json!([]);
			}
			if let Patch::Value(attachments) = &patch.attachments {
				update["attachments"] = json!(attachments_json(attachments));
			}
			// (a preview arriving is no edit)
			update["edited"] = json!(matches!(patch.edited, Patch::Value(_)));
			out(update);
		}
		Event::Delete { channel, id: message } => {
			out(json!({"event": "message_delete", "channel": id(*channel), "id": id(*message)}))
		}
		Event::History { channel, older, messages, .. } => out(json!({
			"event": "history",
			"channel": id(*channel),
			"older": older,
			"messages": messages.iter().map(message_json).collect::<Vec<_>>(),
		})),
		Event::SendResult { nonce, result } => match result {
			Ok(message) => out(json!({"event": "send_result", "nonce": nonce, "ok": true, "message": message_json(&message)})),
			Err(failure) => out(json!({"event": "send_result", "nonce": nonce, "ok": false, "error": failure.label()})),
		},
		Event::DirectPresence(updates) => {
			let updates: Vec<Value> = updates
				.iter()
				.map(|update| {
					let mut entry = json!({"user": id(update.user)});
					if let Some(status) = patch_text(&update.status) {
						entry["status"] = status;
					}
					if let Some(custom) = patch_text(&update.custom_status) {
						entry["mood"] = custom;
					}
					entry
				})
				.collect();
			out(json!({"event": "presence", "updates": updates}));
		}
		// a contact's menu: what Discord didn't take
		Event::UserAction(client_core::user_actions::Event::Written { action, result: Err(failure), .. }) => {
			use client_core::user_actions::Action;
			if matches!(action, Action::Nickname { .. } | Action::Block { .. } | Action::ProfileFriend { friend: false, .. }) {
				out(json!({"event": "action_failed", "message": failure.label()}));
			}
		}
		Event::GroupAction(client_core::group_actions::Event::Written { result: Err(failure), .. }) => {
			out(json!({"event": "action_failed", "message": failure.label()}))
		}
		// (pinned messages come back as a search does; the number says they are ours)
		Event::Search { channel, request, result } if *request >= OWN_REQUESTS => match result {
			Ok(client_core::search::Outcome::Pins(page)) => out(json!({
				"event": "pins",
				"channel": id(*channel),
				// where the next page starts, when there is one (too long for a JSON number)
				"more": page.pin_cursor.map(|cursor| cursor.to_string()),
				"hits": page.hits.iter().map(|hit| json!({
					"id": id(hit.id),
					"channel": id(hit.channel),
					"author": user_json(&hit.author),
					"text": hit.excerpt,
					"time": time_of(hit.id),
					"files": hit.attachments.iter().map(|file| file.filename.clone()).collect::<Vec<_>>(),
				})).collect::<Vec<_>>(),
			})),
			Ok(_) => {}
			Err(failure) => out(json!({"event": "pins", "channel": id(*channel), "error": failure.label(), "hits": []})),
		},
		Event::Pinned { channel, message, pinned, result, .. } => {
			let mut report = json!({"event": "pinned", "channel": id(*channel), "message": id(*message), "pinned": pinned, "ok": result.is_ok()});
			if let Err(failure) = result {
				report["error"] = json!(failure.label());
			}
			out(report);
		}
		Event::ServerAction(client_core::server_actions::Event::Written {
			action: client_core::server_actions::Action::Leave(guild),
			result: Err(failure),
			..
		}) => out(json!({"event": "leave_failed", "server": id(*guild), "error": failure.label()})),
		Event::Search { channel, result, .. } => match result {
			Ok(client_core::search::Outcome::Page(page)) => out(json!({
				"event": "search",
				"channel": id(*channel),
				"total": page.total,
				"hits": page.hits.iter().map(|hit| json!({
					"id": id(hit.id),
					"channel": id(hit.channel),
					"author": user_json(&hit.author),
					"text": hit.excerpt,
					"time": time_of(hit.id),
				})).collect::<Vec<_>>(),
			})),
			Ok(client_core::search::Outcome::Indexing) => {
				out(json!({"event": "search", "channel": id(*channel), "indexing": true, "total": 0, "hits": []}))
			}
			Ok(_) => {}
			Err(failure) => out(json!({"event": "search", "channel": id(*channel), "error": failure.label(), "total": 0, "hits": []})),
		},
		Event::Invite { code, result } => match result {
			Ok(preview) => out(json!({
				"event": "invite",
				"code": code,
				"guild": preview.guild.map(id),
				"name": preview.embed.title,
				"about": preview.about,
				"icon": preview.guild_icon,
				"voice": preview.voice_channel,
			})),
			Err(failure) => out(json!({"event": "invite", "code": code, "error": failure.label()})),
		},
		Event::JoinInvite { result, .. } => match result {
			Ok(_) => out(json!({"event": "joined", "ok": true})),
			Err(failure) => out(json!({"event": "joined", "ok": false, "error": failure.label()})),
		},
		Event::Reactions(client_core::reactions::Event::Delta { channel, message, user, emoji, add, .. }) => out(json!({
			"event": "reaction",
			"channel": id(*channel),
			"message": id(*message),
			"user": id(*user),
			"emoji": emoji.name,
			"custom": emoji.id.map(id),
			"add": add,
		})),
		Event::Reactions(client_core::reactions::Event::Cleared { channel, message, emoji }) => out(json!({
			"event": "reaction_clear",
			"channel": id(*channel),
			"message": id(*message),
			"emoji": emoji.as_ref().and_then(|e| e.name.clone()),
		})),
		// a thread or a forum's post made here (the window opens it), or why not
		Event::PostCreated { parent, result, .. } => match result {
			Ok(post) => out(json!({"event": "thread_created", "parent": id(*parent), "id": id(post.id), "name": post.name})),
			Err(failure) => out(json!({"event": "thread_created", "parent": id(*parent), "error": failure.label()})),
		},
		Event::ChannelAction(client_core::channel_actions::Event::Finished { channel, request, result, .. }) if *request >= OWN_REQUESTS => match result {
			Ok(client_core::channel_actions::Outcome::Channel { channel: thread, .. }) => {
				out(json!({"event": "thread_created", "parent": id(*channel), "id": id(thread.id), "name": thread.name}))
			}
			Ok(_) => {}
			Err(failure) => out(json!({"event": "thread_created", "parent": id(*channel), "error": failure.label()})),
		},
		Event::Disconnected => out(json!({"event": "disconnected"})),
		Event::Resumed => out(json!({"event": "resumed"})),
		_ => {}
	}
}

/// Channel actions and lists of pinned messages asked for from here, not through the client
/// state, are numbered from this.
const OWN_REQUESTS: u64 = 1 << 40;

/// The running connection, with what pumps its events out.
struct Session {
	connection: connection::Connection,
	user: Option<model::Id>,
}

struct Core {
	runtime: tokio::runtime::Handle,
	ctx: egui::Context,
	proxy: tokio_watch::Sender<Option<ApiProxy>>,
	login: Arc<LoginApi>,
	mfa: Option<Arc<MfaChallenge>>,
	session: Option<Session>,
	generation: u64,
	requests: AtomicU64,
	qr: Option<tokio::task::JoinHandle<()>>,
	/// Answers of background work (logins, QR) for the main loop.
	answers: mpsc::Sender<Answer>,
	// --- calls: Serein's client state and its voice engine (apps/desktop's voice.rs), fed
	// every event as the desktop app feeds them; no window is drawn from them
	voice_runtime: Arc<tokio::runtime::Runtime>,
	state: client_core::State,
	voice: voice::Voice,
	messaging: ui::MessagingUi,
	/// The last call report sent, so only changes go out.
	last_call: String,
	last_unread: String,
	last_people: String,
	last_friends: String,
	last_privacy: String,
	last_audio: String,
	/// The window shows its microphone meter (Preferences › Audio/Video): the microphone is
	/// open for it then, and only then.
	meter_wanted: bool,
	meter: Option<discord_voice::audio::Audio>,
	last_level: Option<i32>,
	captcha: Option<CaptchaWait>,
	last_members: String,
	last_profile: String,
	last_servers: String,
	last_own: String,
	last_me: String,
	beats: u64,
	last_rooms: String,
	last_threads: String,
	last_forum: String,
	last_stickers: String,
	/// The window has opened the sticker menu: its catalogue is reported from then on.
	stickers_wanted: bool,
	/// Someone the window wants to write to for the first time: "open" follows once the
	/// conversation is there.
	opening: Option<Id>,
	/// A second call answered during another: its channel, the call left for it, and when.
	/// It is joined once Discord and the audio devices have let go of the first.
	switching: Option<(Id, (Id, u64), std::time::Instant)>,
}

enum Answer {
	Step(Result<Step, String>),
	Token(SessionSecret),
	Failed(String),
	/// Discord wants a person to pass hCaptcha before it goes on with this sign-in
	Captcha(client_core::captcha::Challenge, CaptchaFor),
}

/// What waits on a solved captcha: a password sign-in sent again, or the QR exchange.
enum CaptchaFor {
	Password { login: String, password: String },
	Qr(tokio::sync::oneshot::Sender<client_core::captcha::Solved>),
}

/// Serein's verification window (hCaptcha in a GTK window of its own), open for one challenge.
struct CaptchaWait {
	view: platform::captcha::CaptchaView,
	challenge: client_core::captcha::Challenge,
	waiting: CaptchaFor,
}

impl Core {
	fn next_request(&self) -> u64 {
		self.requests.fetch_add(1, Ordering::Relaxed) + 1
	}

	fn connect(&mut self, secret: SessionSecret, save: bool) {
		if save {
			if let Err(error) = platform::save_session(&secret) {
				log(format!("the session couldn't be saved: {error:?}"));
			}
		}
		self.generation += 1;
		out(json!({"event": "connecting"}));
		// a fresh client state for this connection: its events carry this generation
		self.voice.stop();
		self.switching = None;
		self.state = client_core::State::default();
		self.state.generation = self.generation;
		self.state.auth = client_core::auth::AuthState::Authenticating;
		self.last_friends.clear();
		let connection = connection::Connection::start(
			&self.runtime,
			Arc::new(secret),
			self.generation,
			None,
			BTreeMap::new(),
			self.proxy.subscribe(),
			self.ctx.clone(),
		);
		self.session = Some(Session { connection, user: None });
	}

	/// A call command, as Serein's desktop sends one: a join starts the voice engine, a
	/// leave stops it; then it goes to Discord like any other.
	fn voice_command(&mut self, command: Command) {
		if let Command::Voice(control) = &command {
			if let client_core::voice::Command::Join { channel, request, ring, .. } = control {
				if let Err(message) = self.voice.begin(&self.state, *ring) {
					self.state.apply_voice(client_core::voice::Event::Failed { channel: *channel, request: *request, message });
					out(json!({"event": "call_failed", "message": message}));
					return;
				}
			}
			if matches!(control, client_core::voice::Command::Leave { .. }) {
				self.voice.hang_up(&self.state);
			}
		}
		self.command(command);
	}

	/// What the window shows of calls: the incoming one, the active one (its phase and its
	/// people, who is speaking), and the private calls going on; sent only when it changes.
	/// Discord's own unread state: {channel: [unread, count, mentions, muted]} for every channel
	/// with something new, so the counts here match the other devices. Sent when it changes (a
	/// timed mute running out is such a change).
	fn report_unread(&mut self) {
		if !self.state.gateway_connected {
			return;
		}
		let mut channels = serde_json::Map::new();
		for channel in &self.state.channels {
			let unread = self.state.channel_unread(channel) == Some(true);
			let count = self.state.unread_count(channel.id);
			let mentions = self.state.mention_count(channel.id);
			if unread || count > 0 || mentions > 0 {
				channels.insert(id(channel.id), json!([unread, count, mentions, self.muted(channel)]));
			}
		}
		let report = json!({"event": "unread", "channels": channels});
		let key = report.to_string();
		if key != self.last_unread {
			self.last_unread = key;
			out(report);
		}
	}

	/// Who is in each server voice channel, and in each private call not joined here.
	/// The private conversations (new groups appear here) and the friend requests, as the
	/// client state keeps them. Sent when they change.
	fn report_people(&mut self) {
		if !self.state.gateway_connected {
			return;
		}
		let requests: Vec<Value> = self
			.state
			.pending_friends()
			.map(|(user, _, incoming)| json!({"user": user_json(user), "incoming": incoming}))
			.collect();
		let report = json!({
			"event": "people",
			"conversations": conversations_json(&self.state.channels),
			"requests": requests,
		});
		let key = report.to_string();
		if key != self.last_people {
			self.last_people = key;
			out(report);
		}
	}

	/// The friends, with the names given to them here ("nickname"), and the people blocked, as the
	/// client state keeps them. Sent when they change, and only once Discord has taken what was asked:
	/// the state shows a block before that.
	fn report_friends(&mut self) {
		if !self.state.gateway_connected || !self.state.friends_known() || self.state.user_action_pending() {
			return;
		}
		let friends: Vec<Value> = self
			.state
			.friends()
			.map(|user| {
				let mut entry = user_json(user);
				entry["note"] = json!(self.state.friend_username(user.id));
				entry["nickname"] = json!(self.state.friend_nickname(user.id));
				entry
			})
			.collect();
		// (Discord's list of restricted people has the ignored ones too)
		let blocked: Vec<Value> = self
			.state
			.restricted_users()
			.filter(|(user, _, ignored)| !*ignored && self.state.user_blocked(user.id) == Some(true))
			.map(|(user, _, _)| user_json(user))
			.collect();
		let report = json!({"event": "friends", "friends": friends, "blocked": blocked});
		let key = report.to_string();
		if key != self.last_friends {
			self.last_friends = key;
			out(report);
		}
	}

	/// An action the client state let through goes to Discord; one it refused is told.
	fn act(&self, command: Option<Command>, refused: &str) {
		match command {
			Some(command) => self.command(command),
			None => out(json!({"event": "action_failed", "message": refused})),
		}
	}

	/// Discord's privacy settings (who may write to you, who may add you), once loaded.
	fn report_privacy(&mut self) {
		let settings = &self.state.messaging_permissions;
		let Some(snapshot) = &settings.snapshot else { return };
		let flags = snapshot.friend_source_flags;
		let report = json!({
			"event": "privacy",
			"allow_dms": snapshot.default_allow_dms,
			"filter_requests": snapshot.default_filter_requests,
			"spam_filter": snapshot.spam_filter,
			"everyone": flags & 8 != 0 || flags == 14,
			"friends_of_friends": flags & 2 != 0,
			"server_members": flags & 4 != 0,
			"pending": settings.pending,
			"error": settings.error.as_ref().map(|failure| failure.label()),
		});
		let key = report.to_string();
		if key != self.last_privacy {
			self.last_privacy = key;
			out(report);
		}
	}

	/// The microphones and speakers there are, the ones chosen, their levels and the voice
	/// processing (Preferences › Audio/Video).
	fn report_audio(&mut self) {
		let ui = &self.messaging;
		let pairs = |list: &Vec<(String, String)>| list.iter().map(|(id, name)| json!([id, name])).collect::<Vec<_>>();
		let processing = ui.voice_processing.effective();
		let report = json!({
			"event": "audio",
			"inputs": pairs(&ui.voice_inputs),
			"outputs": pairs(&ui.voice_outputs),
			"cameras": pairs(&ui.voice_cameras),
			"camera": ui.voice_camera_device,
			"meter": true,
			"input": ui.voice_input,
			"output": ui.voice_output,
			"input_percent": ui.voice_gain.input_percent,
			"output_percent": ui.voice_gain.output_percent,
			"profile": format!("{:?}", ui.voice_processing.profile),
			"echo_cancellation": processing.echo_cancellation,
			"automatic_gain": processing.automatic_gain,
			"status": ui.voice_device_status,
		});
		let key = report.to_string();
		if key != self.last_audio {
			self.last_audio = key;
			out(report);
		}
	}

	/// The microphone's level for the window's meter: Serein's local microphone test with the
	/// speakers at nothing, so nobody hears themselves. A call has the microphone to itself.
	fn poll_meter(&mut self) {
		let level = if self.meter_wanted && self.state.voice.active.is_none() {
			let ui = &self.messaging;
			let devices = discord_voice::audio::Devices { input: ui.voice_input.clone(), output: ui.voice_output.clone() };
			if self.meter.is_none() {
				match discord_voice::audio::Audio::preview(devices.clone(), |_| {}) {
					Ok(audio) => self.meter = Some(audio),
					Err(error) => {
						log(format!("no microphone meter: {error}"));
						self.meter_wanted = false;
					}
				}
			}
			self.meter.as_ref().map(|audio| {
				audio.set_devices(devices);
				audio.set_gain(ui.voice_gain.input_percent, 0);
				audio.set_processing(ui.voice_processing.effective());
				audio.set_ready(true);
				audio.preview_level_db() as i32
			})
		} else {
			self.meter = None;
			None
		};
		if level != self.last_level {
			self.last_level = level;
			out(json!({"event": "audio_level", "level": level}));
		}
	}

	/// The people of the server channel last asked for: groups (a role's name, Online,
	/// Offline) and members, as the Gateway's member list gives them.
	fn report_members(&mut self) {
		let Some(list) = &self.state.members else { return };
		let roles: BTreeMap<Id, String> = list
			.guild
			.and_then(|guild| self.state.permissions.guilds.get(&guild))
			.and_then(|guild| guild.roles.as_ref())
			.map(|roles| roles.iter().map(|role| (role.id, role.name.clone())).collect())
			.unwrap_or_default();
		let mut rows = Vec::new();
		let count = if list.lazy { (list.total as usize).min(200) } else { list.slots.len() };
		for index in 0..count {
			let slot = if list.lazy { self.state.member_slot(index) } else { list.slots.get(index).and_then(Option::as_ref) };
			match slot {
				Some(model::MemberSlot::Group(group)) => {
					let name = match group.as_str() {
						"online" => "Online".to_owned(),
						"offline" => "Offline".to_owned(),
						other => other.parse::<u64>().ok().and_then(|role| roles.get(&Id(role)).cloned()).unwrap_or_else(|| other.to_owned()),
					};
					let size = list.groups.iter().find(|(id, _)| id == group).map_or(0, |(_, n)| *n);
					rows.push(json!({"group": name, "count": size}));
				}
				Some(model::MemberSlot::Person(member)) => {
					let mut user = user_json(&member.user);
					if let Some(nick) = &member.nick {
						user["name"] = json!(nick);
					}
					rows.push(json!({
						"user": user,
						"roles": member.roles.iter().map(|role| id(*role)).collect::<Vec<_>>(),
						"status": member.status,
						"mood": member.custom_status,
					}));
				}
				None => {}
			}
		}
		let report = json!({"event": "members", "channel": id(list.channel), "total": list.total, "rows": rows});
		let key = report.to_string();
		if key != self.last_members {
			self.last_members = key;
			out(report);
		}
	}

	/// Your own profile while it's edited (loaded, saving, a problem), and you yourself when
	/// your name or picture changes.
	fn report_own(&mut self) {
		if let Some(user) = &self.state.user {
			let me = user_json(user);
			let key = me.to_string();
			if key != self.last_me && !self.last_me.is_empty() {
				out(json!({"event": "me", "user": me}));
			}
			self.last_me = key;
		}
		let own = &self.state.own_profile;
		let report = json!({
			"event": "own_profile",
			"loading": own.loading,
			"saving": own.saving,
			"error": own.error,
			"name": own.data.as_ref().and_then(|d| d.global_name.clone()),
			"bio": own.data.as_ref().map(|d| d.bio.clone()),
			"pronouns": own.data.as_ref().map(|d| d.pronouns.clone()),
			"loaded": own.data.is_some(),
		});
		let key = report.to_string();
		if key != self.last_own {
			self.last_own = key;
			out(report);
		}
	}

	/// The profile last asked for, once Discord has answered.
	fn report_profile(&mut self) {
		let Some(view) = &self.state.profile else { return };
		let report = match &view.data {
			Some(profile) => json!({
				"event": "profile",
				"user": user_json(&profile.user),
				"username": profile.username,
				"bio": profile.guild.as_ref().map(|g| g.bio.clone()).filter(|bio| !bio.is_empty()).unwrap_or_else(|| profile.bio.clone()),
				"pronouns": profile.pronouns,
				"nick": profile.guild.as_ref().and_then(|g| g.nick.clone()),
				"roles": profile.guild.as_ref().map(|g| g.roles.iter().map(|role| id(*role)).collect::<Vec<_>>()).unwrap_or_default(),
				"banner_color": profile.accent_color.map(|color| format!("#{color:06x}")),
				"connections": profile.connections.iter().map(|c| json!({"kind": c.kind, "name": c.name, "verified": c.verified})).collect::<Vec<_>>(),
				"mutual_servers": profile.mutual_guilds.iter().map(|g| id(g.id)).collect::<Vec<_>>(),
				"mutual_friends": profile.mutual_friends.iter().map(user_json).collect::<Vec<_>>(),
			}),
			None => json!({"event": "profile", "user": {"id": id(view.user)}, "loading": view.loading, "error": view.error}),
		};
		let key = report.to_string();
		if key != self.last_profile {
			self.last_profile = key;
			out(report);
		}
	}

	/// The servers again when they change: a joined or left one, new channels.
	fn report_servers(&mut self) {
		let Some(user) = self.state.user.as_ref().map(|user| user.id) else { return };
		if !self.state.gateway_connected {
			return;
		}
		let servers = servers_json(&self.state.guilds, &self.state.channels, &self.state.permissions, user);
		let key = Value::Array(servers.clone()).to_string();
		if self.last_servers.is_empty() {
			// the first look: READY has just sent these
			self.last_servers = key;
		} else if key != self.last_servers {
			self.last_servers = key;
			out(json!({"event": "servers", "servers": servers}));
		}
	}

	fn direct_with(&self, user: Id) -> Option<Id> {
		self.state.channels.iter().find(|c| c.guild.is_none() && c.kind == 1 && c.recipients.len() == 1 && c.recipients[0].id == user).map(|c| c.id)
	}

	/// The conversation asked for with "open_dm", once it is there.
	fn report_opened(&mut self) {
		if let Some(channel) = self.opening.and_then(|user| self.direct_with(user)) {
			self.opening = None;
			out(json!({"event": "open", "channel": id(channel)}));
		}
	}

	/// The active threads of the servers' text channels, by channel, latest first; "joined" ones
	/// are listed in the sidebar. (Threads are channels, their own messages come as any other's.)
	fn report_threads(&mut self) {
		if !self.state.gateway_connected {
			return;
		}
		let mut parents: BTreeMap<String, Vec<Value>> = BTreeMap::new();
		let mut threads: Vec<&model::Channel> = self.state.channels.iter().filter(|c| matches!(c.kind, 10..=12)).collect();
		threads.sort_by_key(|c| std::cmp::Reverse(c.last_message.unwrap_or(c.id)));
		for thread in threads {
			let Some(parent) = thread.parent_id else { continue };
			parents.entry(id(parent)).or_default().push(json!({
				"id": id(thread.id),
				"name": thread.name,
				"kind": thread.kind,
				"joined": self.state.thread_joined(thread),
				"count": thread.message_count,
				"last_time": time_of(thread.last_message.unwrap_or(thread.id)),
			}));
		}
		let report = json!({"event": "threads", "parents": parents});
		let key = report.to_string();
		if key != self.last_threads {
			self.last_threads = key;
			out(report);
		}
	}

	/// The forum last opened: its posts, its tags and whether there are more.
	fn report_forum(&mut self) {
		let Some(parent) = self.state.posts.parent else { return };
		let tags: Vec<Value> = self
			.state
			.forum_tags(parent)
			.iter()
			.filter(|tag| self.state.can_apply_tag(parent, tag))
			.map(|tag| json!({"id": id(tag.id), "name": tag.name}))
			.collect();
		// who wrote last in each, a few at a time (the client state asks this of the forum on
		// screen, which here is the one opened)
		let wanted: Vec<Id> = {
			let listed: Vec<Id> = self.state.forum_posts(parent).iter().take(40).map(|post| post.id).collect();
			let before = std::mem::replace(&mut self.state.selected, Some(parent));
			let wanted = listed.into_iter().filter(|post| self.state.needs_post_summary(*post)).take(client_core::forum::SUMMARY_BATCH).collect();
			self.state.selected = before;
			wanted
		};
		if !wanted.is_empty() {
			let before = std::mem::replace(&mut self.state.selected, Some(parent));
			let command = self.state.request_post_summaries(wanted);
			self.state.selected = before;
			if let Some(command) = command {
				self.command(command);
			}
		}
		let list: Vec<Value> = self
			.state
			.forum_posts(parent)
			.iter()
			.map(|post| {
				let latest = self.state.post_summary(post.id).and_then(|summary| summary.latest.as_ref());
				let picture = self.state.post_preview(post.id).and_then(|media| media.proxy_url.clone().or(media.url.clone()));
				json!({
					"id": id(post.id),
					"name": post.name,
					"count": post.message_count,
					"last_time": time_of(post.last_message.unwrap_or(post.id)),
					"tags": self.state.post_tags(post).iter().map(|tag| tag.name.clone()).collect::<Vec<_>>(),
					"author": latest.map(|l| l.author.clone()),
					"text": latest.map(|l| l.excerpt.clone()),
					"picture": picture,
				})
			})
			.collect();
		let posts = &self.state.posts;
		let report = json!({
			"event": "forum",
			"channel": id(parent),
			"loading": posts.loading,
			"more": posts.more && posts.loaded < model::forum::MAX_POSTS,
			"error": posts.error.or(self.state.posting.error),
			"can_post": self.state.can_create_post(parent),
			"needs_tag": self.state.forum_requires_tag(parent),
			"tags": tags,
			"posts": list,
		});
		let key = report.to_string();
		if key != self.last_forum {
			self.last_forum = key;
			out(report);
		}
	}

	/// The stickers to choose from: each server's own, then Discord's packs.
	fn report_stickers(&mut self) {
		if !self.stickers_wanted {
			return;
		}
		let mut sets: Vec<Value> = self
			.state
			.guilds
			.iter()
			.filter_map(|guild| {
				let own: Vec<Value> = guild.stickers.iter().flatten().filter(|s| s.available).map(sticker_json).collect();
				(!own.is_empty()).then(|| json!({"name": guild.name, "guild": id(guild.id), "stickers": own}))
			})
			.collect();
		sets.extend(self.state.stickers.packs.iter().map(|pack| {
			json!({"name": pack.name, "guild": null, "stickers": pack.stickers.iter().map(sticker_json).collect::<Vec<_>>()})
		}));
		let report = json!({
			"event": "stickers",
			"sets": sets,
			// without Nitro a server's stickers go only to that server
			"anywhere": self.state.stickers.external_allowed,
			"loading": self.state.stickers.loading,
			"error": self.state.stickers.error,
		});
		let key = report.to_string();
		if key != self.last_stickers {
			self.last_stickers = key;
			out(report);
		}
	}

	fn report_rooms(&mut self) {
		let mut rooms: BTreeMap<String, Vec<Value>> = BTreeMap::new();
		for entry in &self.state.voice.roster {
			let user = entry.member.as_ref().map(|member| {
				let mut user = user_json(&member.user);
				if let Some(nick) = &member.nick {
					user["name"] = json!(nick);
				}
				user
			});
			rooms.entry(id(entry.channel)).or_default().push(json!({
				"user": id(entry.participant.user),
				"person": user,
				"muted": entry.participant.muted || entry.participant.server_muted,
				"video": entry.participant.video,
				"streaming": entry.participant.streaming,
			}));
		}
		for (channel, participants) in self.state.voice.dm_call_participants() {
			if participants.is_empty() {
				continue;
			}
			rooms.entry(id(channel)).or_default().extend(participants.iter().map(|participant| json!({
				"user": id(participant.user),
				"muted": participant.muted,
				"video": participant.video,
				"streaming": participant.streaming,
			})));
		}
		let report = json!({"event": "rooms", "channels": rooms});
		let key = report.to_string();
		if key != self.last_rooms {
			self.last_rooms = key;
			out(report);
		}
	}

	/// Muted in Discord now: a conversation, or a channel, its category or its server, or a thread.
	fn muted(&self, channel: &model::Channel) -> bool {
		if channel.guild.is_none() {
			return self.state.dm_muted(channel.id) == Some(true);
		}
		let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_millis() as i64;
		self.state.muted_for_guild_rail(channel)
			|| self.state.thread_member(channel.id).is_some_and(|member| member.muted_at(now))
	}

	/// A message that came in, once the client state has seen it: whether it may ring and pop up
	/// is Serein's decision (it queues a notification, or doesn't), and it names you if it added
	/// to the channel's mentions. Without Discord's notification settings nothing is said of it.
	fn report_message(&mut self, channel: Id, message: Id, mentions: u32, mut report: Value) {
		let mut allowed = false;
		while let Some(notification) = self.state.take_notification() {
			allowed |= notification.message == message;
		}
		if self.state.notification_preferences_known() {
			if let Some(place) = self.state.channel(channel) {
				// (what was missed comes before the connection counts as back: Serein allows nothing then)
				let connected = self.state.gateway_connected;
				report["quiet"] = json!(self.muted(place) || (connected && !allowed));
				if connected && place.guild.is_some() {
					report["named"] = json!(self.state.mention_count(channel) > mentions);
				}
			}
		}
		out(json!({"event": "message", "message": report}));
	}

	/// The second call, once the first one is over (as Serein's own call switch waits).
	fn finish_switch(&mut self) {
		let Some((channel, from, started)) = self.switching else { return };
		let voice = &self.state.voice;
		if voice.active.is_some() {
			self.switching = None;
		} else if voice.incoming != Some(channel) && !voice.has_dm_call(channel) {
			self.switching = None;
			out(json!({"event": "call_failed", "message": "The caller has hung up."}));
		} else if (voice.departed == Some(from) || voice.abandoned == Some(from)) && self.messaging.voice_switch_ready {
			self.switching = None;
			match self.state.start_call(channel, false) {
				Some(command) => self.voice_command(command),
				None => out(json!({"event": "call_failed", "message": "This call can't be answered now."})),
			}
		} else if started.elapsed() >= std::time::Duration::from_secs(12) {
			self.switching = None;
			out(json!({"event": "call_failed", "message": "The first call didn't end in time. Try answering again."}));
		}
	}

	fn report_call(&mut self) {
		// our call, while Discord rings the people called
		let ringing = self.state.outgoing_ring();
		let voice = &self.state.voice;
		let speaking: Vec<String> = self.messaging.voice_speaking.iter().map(|user| id(*user)).collect();
		// how loud each person is here, and whom you've muted for yourself
		let volumes = self.messaging.voice_user_volume_overrides();
		let silenced = self.messaging.voice_user_mutes();
		let active = voice.active.as_ref().map(|call| {
			json!({
				"channel": id(call.channel),
				"guild": call.guild.map(id),
				"phase": format!("{:?}", call.phase),
				"muted": call.muted,
				"deafened": call.deafened,
				"camera": call.camera,
				"connected_ms": call.connected_at.map(|at| at.elapsed().as_millis() as u64),
				"watching": call.watching.map(id),
				"error": call.error,
				"ringing": ringing == Some(call.channel),
				"participants": call.participants.iter().map(|p| json!({
					"user": id(p.user), "muted": p.muted || p.server_muted, "deafened": p.deafened || p.server_deafened,
					"video": p.video, "streaming": p.streaming,
					"volume": volumes.iter().find(|(user, _)| *user == p.user.0).map_or(100, |(_, percent)| *percent),
					"silenced": silenced.contains(&p.user.0),
				})).collect::<Vec<_>>(),
			})
		});
		let report = json!({
			"event": "call",
			"incoming": voice.incoming.map(id),
			// shown but not rung, as in Serein: muted, blocked, Do Not Disturb
			"incoming_quiet": self.state.notification_preferences_known()
				&& voice.incoming.is_some_and(|channel| !self.state.notification_allowed(channel)),
			"active": active,
			"speaking": speaking,
			// "answer" during another call ends that one first
			"switches": true,
			"sharing": self.messaging.screen.sharing,
			"share_status": self.messaging.screen.status.to_string(),
		});
		// the time in a call changes all the time; report the rest's changes only
		let mut key = report.clone();
		if let Some(active) = key.get_mut("active").and_then(Value::as_object_mut) {
			active.remove("connected_ms");
		}
		let key = key.to_string();
		if key != self.last_call {
			self.last_call = key;
			out(report);
		}
	}

	fn command(&self, command: Command) {
		if let Some(session) = &self.session {
			if let Err(error) = session.connection.commands.try_send(command) {
				log(format!("a command was dropped: {error}"));
			}
		}
	}

	fn handle(&mut self, request: Value) {
		let cmd = request["cmd"].as_str().unwrap_or("");
		match cmd {
			"restore" => match platform::load_session() {
				Ok(Some(secret)) => self.connect(secret, false),
				Ok(None) => out(json!({"event": "signed_out"})),
				Err(error) => out(json!({"event": "signed_out", "reason": format!("{error:?}")})),
			},
			"login" => {
				let (login, password) = (
					request["login"].as_str().unwrap_or("").to_owned(),
					request["password"].as_str().unwrap_or("").to_owned(),
				);
				let (api, answers) = (self.login.clone(), self.answers.clone());
				self.runtime.spawn(async move {
					let result = api.login(&login, &password, None).await.map_err(|error| error.to_string());
					let answer = match result {
						Ok(Step::Captcha(challenge)) => Answer::Captcha(challenge, CaptchaFor::Password { login, password }),
						other => Answer::Step(other),
					};
					let _ = answers.send(answer).await;
				});
			}
			"mfa" => {
				let Some(challenge) = self.mfa.clone() else {
					out(json!({"event": "login_failed", "message": "Sign in with your password first."}));
					return;
				};
				let method = match request["method"].as_str() {
					Some("sms") => MfaMethod::Sms,
					Some("backup") => MfaMethod::Backup,
					_ => MfaMethod::Totp,
				};
				let code = request["code"].as_str().unwrap_or("").to_owned();
				let (api, answers) = (self.login.clone(), self.answers.clone());
				self.runtime.spawn(async move {
					let answer = match api.mfa(&challenge, method, &code).await {
						Ok(secret) => Answer::Token(secret),
						Err(error) => Answer::Failed(error.to_string()),
					};
					let _ = answers.send(answer).await;
				});
			}
			"sms" => {
				if let Some(challenge) = self.mfa.clone() {
					let (api, answers) = (self.login.clone(), self.answers.clone());
					self.runtime.spawn(async move {
						if let Err(error) = api.send_sms(&challenge).await {
							let _ = answers.send(Answer::Failed(error.to_string())).await;
						}
					});
				}
			}
			"qr_start" => self.start_qr(),
			"qr_stop" => {
				if let Some(task) = self.qr.take() {
					task.abort();
				}
			}
			"logout" => {
				// the call ends with the session; the state starts again at the next sign-in
				if let Some(command) = self.state.leave_call() {
					self.voice_command(command);
				}
				self.voice.stop();
				self.session = None;
				self.state = client_core::State::default();
				self.last_call.clear();
				self.last_unread.clear();
				self.last_people.clear();
				self.last_friends.clear();
				self.last_privacy.clear();
				self.last_rooms.clear();
				self.last_threads.clear();
				self.last_forum.clear();
				self.last_stickers.clear();
				let _ = platform::forget_session();
				out(json!({"event": "signed_out"}));
			}
			"history" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let before = parse_id(&request["before"]);
					let request = self.next_request();
					self.command(Command::History { channel, before, after: None, request });
				}
			}
			// {channel, text, nonce?, reply?}: reply names the message answered
			"send" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let content = request["text"].as_str().unwrap_or("").to_owned();
					let nonce = request_nonce(&request);
					let reply = parse_id(&request["reply"]).map(client_core::Reply::to);
					let sticker = parse_id(&request["sticker"]);
					self.command(Command::Send { sticker, channel, content, nonce, reply });
				}
			}
			// the sticker menu opened: its catalogue follows, and again when it changes
			"stickers" => {
				self.stickers_wanted = true;
				self.last_stickers.clear();
				if let Some(command) = self.state.request_sticker_packs() {
					self.command(command);
				}
			}
			// a forum's posts: {channel, more?}
			"forum" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let more = request["more"].as_bool() == Some(true);
					if !more {
						self.state.reload_forum_posts(channel);
						self.last_forum.clear();
					}
					if let Some(command) = self.state.request_forum_posts(channel, more) {
						self.command(command);
					}
				}
			}
			// a forum's new post: {channel, title, text, tags: [id]}
			"new_post" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let tags: Vec<Id> = request["tags"].as_array().map(|list| list.iter().filter_map(parse_id).collect()).unwrap_or_default();
					let title = request["title"].as_str().unwrap_or("").to_owned();
					let text = request["text"].as_str().unwrap_or("").to_owned();
					match self.state.create_post_with_attachments(channel, &title, &text, &[], &tags) {
						Some(command) => self.command(command),
						None => {
							let error = self.state.posting.error.unwrap_or("This post can't be made: it needs a title and a message.");
							out(json!({"event": "thread_created", "parent": id(channel), "error": error}));
						}
					}
				}
			}
			// a new thread in a text channel: {channel, name, message?} (from that message)
			"new_thread" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let action = client_core::channel_actions::Action::CreateThread {
						name: request["name"].as_str().unwrap_or("").trim().to_owned(),
						message: parse_id(&request["message"]),
					};
					let guild = self.state.channel(channel).and_then(|c| c.guild);
					match guild {
						Some(guild) if action.valid() && self.state.can_create_thread(channel) => {
							let request = OWN_REQUESTS + self.next_request();
							self.command(Command::ChannelAction { guild, channel, request, action });
						}
						_ => out(json!({"event": "thread_created", "parent": id(channel), "error": "You can't start a thread here."})),
					}
				}
			}
			"edit" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					let content = request["text"].as_str().unwrap_or("").to_owned();
					let request = self.next_request();
					self.command(Command::Edit { request, channel, message, content });
				}
			}
			// people: {cmd: "add_friend", username}, {cmd: "friend_request", user, accept}
			"add_friend" => {
				let username = request["username"].as_str().unwrap_or("").trim().to_owned();
				match self.state.add_friend(&username) {
					Some(command) => self.command(command),
					None => out(json!({"event": "action_failed", "message": self.state.status})),
				}
			}
			"friend_request" => {
				if let Some(user) = parse_id(&request["user"]) {
					let accept = request["accept"].as_bool().unwrap_or(false);
					match self.state.resolve_friend_request(user, accept) {
						Some(command) => self.command(command),
						None => out(json!({"event": "action_failed", "message": self.state.status})),
					}
				}
			}
			// the direct conversation with someone, made if there is none yet
			"open_dm" => {
				if let Some(user) = parse_id(&request["user"]) {
					self.opening = Some(user);
					if self.direct_with(user).is_none() {
						let known = self.state.channels.iter().flat_map(|c| c.recipients.iter()).find(|u| u.id == user).cloned();
						let command = match self.state.open_friend_dm(user) {
							Some(command) => Some(command),
							None => known.and_then(|person| self.state.open_user_dm(&person)),
						};
						match command {
							Some(command) => self.command(command),
							None => {
								self.opening = None;
								out(json!({"event": "action_failed", "message": "A conversation with them can't be opened."}));
							}
						}
					}
					self.report_opened();
				}
			}
			// {users: [...]}: a group conversation with these friends (or the one there is);
			// {channel, users}: these people added to a group
			"group" => {
				let users: Vec<Id> = request["users"].as_array().map(|users| users.iter().filter_map(parse_id).collect()).unwrap_or_default();
				if let Some(channel) = parse_id(&request["channel"]) {
					for user in users {
						let request = self.next_request();
						self.command(Command::GroupAction {
							action: client_core::group_actions::Action::AddRecipient { channel, user },
							request,
						});
					}
				} else if let Some(existing) = self.state.channels.iter().find(|channel| {
					channel.guild.is_none() && channel.kind == 3 && channel.recipients.len() == users.len()
						&& users.iter().all(|user| channel.recipients.iter().any(|r| r.id == *user))
				}) {
					out(json!({"event": "open", "channel": id(existing.id)}));
				} else {
					match self.state.create_group_dm(&users) {
						Some(command) => self.command(command),
						None => out(json!({"event": "action_failed", "message": self.state.status})),
					}
				}
			}
			// Discord's privacy settings: {cmd: "privacy"} loads; {cmd: "privacy", key, value} changes one
			"privacy" => {
				use model::messaging_permissions::Change;
				let value = &request["value"];
				let change = match request["key"].as_str() {
					None => None,
					Some("allow_dms") => value.as_bool().map(Change::DefaultAllowDms),
					Some("filter_requests") => value.as_bool().map(Change::DefaultFilterRequests),
					Some("spam_filter") => value.as_u64().map(|v| Change::SpamFilter(v as u32)),
					Some("everyone") => value.as_bool().map(Change::Everyone),
					Some("friends_of_friends") => value.as_bool().map(Change::FriendsOfFriends),
					Some("server_members") => value.as_bool().map(Change::ServerMembers),
					Some(_) => return,
				};
				let command = match change {
					Some(change) => self.state.update_messaging_permissions(change),
					None => self.state.request_messaging_permissions(),
				};
				if let Some(command) = command {
					self.command(command);
				}
			}
			// Preferences › Audio/Video: {refresh} looks for devices; {input, output} chooses them
			// ("" for the system's own), {camera} too; {input_percent, output_percent}; {profile};
			// {meter: true/false} opens and closes the microphone for the window's level meter
			"audio" => {
				if request["refresh"].as_bool() == Some(true) {
					self.messaging.voice_refresh_devices = true;
					self.messaging.voice_refresh_cameras = true;
				}
				if let Some(on) = request["meter"].as_bool() {
					self.meter_wanted = on;
				}
				if let Some(camera) = request["camera"].as_str() {
					self.messaging.voice_camera_device = (!camera.is_empty()).then(|| camera.to_owned());
				}
				if let Some(input) = request["input"].as_str() {
					self.messaging.voice_input = (!input.is_empty()).then(|| input.to_owned());
				}
				if let Some(output) = request["output"].as_str() {
					self.messaging.voice_output = (!output.is_empty()).then(|| output.to_owned());
				}
				if let Some(percent) = request["input_percent"].as_u64() {
					self.messaging.voice_gain.input_percent = percent.min(200) as u16;
				}
				if let Some(percent) = request["output_percent"].as_u64() {
					self.messaging.voice_gain.output_percent = percent.min(200) as u16;
				}
				match request["profile"].as_str() {
					Some("VoiceIsolation") => self.messaging.voice_processing.profile = model::voice_settings::InputProfile::VoiceIsolation,
					Some("Studio") => self.messaging.voice_processing.profile = model::voice_settings::InputProfile::Studio,
					_ => {}
				}
				self.ctx.request_repaint();
			}
			// older messages: {cmd: "history", channel, before} (above); a search in a conversation
			"search" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let query = request["query"].as_str().unwrap_or("").trim().to_owned();
					if query.is_empty() {
						return;
					}
					let guild = self.state.channel(channel).and_then(|c| c.guild);
					let offset = request["offset"].as_u64().unwrap_or(0) as u32;
					let request = self.next_request();
					self.command(Command::Search { channel, guild, query, before: None, offset, oldest: false, request });
				}
			}
			// the people of a server's channel (its member list)
			"members" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					if let Some(command) = self.state.select(channel) {
						self.command(command);
					}
					if let Some(command) = self.state.request_members() {
						self.command(command);
					}
				}
			}
			// someone's profile: {user, channel?} (a server's channel gives their roles there)
			"profile" => {
				if let Some(user) = parse_id(&request["user"]) {
					let guild = parse_id(&request["channel"]).and_then(|channel| self.state.channel(channel)).and_then(|c| c.guild);
					if let Some(command) = self.state.request_profile(user, guild) {
						self.command(command);
					}
				}
			}
			// invites: {cmd: "invite", code} shows what it is; {cmd: "join", code} joins
			"invite" | "join" => {
				let code = request["code"].as_str().unwrap_or("").trim();
				// a whole link or just the code
				let code = code.rsplit('/').next().unwrap_or("").split('?').next().unwrap_or("").to_owned();
				if code.is_empty() {
					return;
				}
				let command = if cmd == "join" { self.state.join_invite(code) } else { self.state.request_invite(code) };
				match command {
					Some(command) => self.command(command),
					None => out(json!({"event": "invite", "error": self.state.status})),
				}
			}
			// video in the call: your camera {on}; your screen {on} (the system's screen picker
			// chooses what); watching someone's screen {user} or none
			"camera" => {
				let on = request["on"].as_bool().unwrap_or(false);
				match self.state.set_call_camera(on) {
					Some(command) => self.voice_command(command),
					None => if on { out(json!({"event": "call_failed", "message": "The camera can't be turned on in this call."})) },
				}
			}
			"share" => {
				let on = request["on"].as_bool().unwrap_or(false);
				if on {
					let Some(call) = self.state.voice.active.as_ref() else { return };
					self.messaging.screen.context = Some((self.state.generation, call.channel, call.request));
					self.messaging.screen.request = Some(ui::screen::Request::Start(discord_voice::screen::Settings {
						source: discord_voice::screen::SourceId::Portal,
						width: 1280,
						height: 720,
						fps: 30,
						cursor: true,
						// the computer's sound goes with the screen, as in Discord ({audio: false} to leave it out)
						audio: request["audio"].as_bool().unwrap_or(true),
					}));
				} else {
					self.messaging.screen.request = Some(ui::screen::Request::Stop);
				}
				self.ctx.request_repaint();
			}
			"watch" => {
				match parse_id(&request["user"]) {
					Some(user) => {
						if self.state.watch_stream(user).is_none() {
							out(json!({"event": "call_failed", "message": "That screen can't be watched now."}));
						}
					}
					None => self.state.stop_watching(),
				}
				self.ctx.request_repaint();
			}
			// {channel, message, emoji (the emoji itself, or a server emoji's name), custom?, add}
			"react" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					let emoji = model::ReactionEmoji {
						id: parse_id(&request["custom"]),
						name: request["emoji"].as_str().map(str::to_owned),
					};
					if !emoji.valid() {
						return;
					}
					let add = request["add"].as_bool().unwrap_or(true);
					let request = self.next_request();
					self.command(Command::Reactions(client_core::reactions::Command::Set { channel, message, emoji, add, request }));
				}
			}
			// your profile: {cmd: "own_profile"} loads it; {cmd: "save_profile", name?, bio?, pronouns?,
			// avatar?: a picture file, remove_avatar?: true} changes what's given
			"own_profile" => {
				if let Some(command) = self.state.load_own_profile() {
					self.command(command);
				}
			}
			"save_profile" => {
				let mut changes = model::ProfileEdit::default();
				if let Some(name) = request["name"].as_str() {
					let name = name.trim();
					changes.global_name = Some((!name.is_empty()).then(|| name.to_owned()));
				}
				if let Some(bio) = request["bio"].as_str() {
					changes.bio = Some(bio.to_owned());
				}
				if let Some(pronouns) = request["pronouns"].as_str() {
					changes.pronouns = Some(pronouns.trim().to_owned());
				}
				if request["remove_avatar"].as_bool() == Some(true) {
					changes.avatar = Some(None);
				} else if let Some(path) = request["avatar"].as_str() {
					match avatar_data_uri(std::path::Path::new(path)) {
						Some(uri) => changes.avatar = Some(Some(uri)),
						None => {
							out(json!({"event": "own_profile_failed", "message": "That picture couldn't be read."}));
							return;
						}
					}
				}
				match self.state.save_own_profile(changes) {
					Some(command) => self.command(command),
					None => out(json!({"event": "own_profile_failed",
						"message": self.state.own_profile.error.unwrap_or("Open your profile again, then save.")})),
				}
			}
			// a conversation's pinned messages, newest pin first: {channel, before?: "more" of the page before}
			"pins" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let before = request["before"].as_str().and_then(|cursor| cursor.parse::<i128>().ok());
					let request = OWN_REQUESTS + self.next_request();
					self.command(Command::Pins { channel, before, request });
				}
			}
			// {channel, message, pinned}
			"pin" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					let pinned = request["pinned"].as_bool().unwrap_or(true);
					if self.state.permission(channel, model::permissions::PIN_MESSAGES) != Some(true) {
						out(json!({"event": "pinned", "channel": id(channel), "message": id(message), "pinned": pinned, "ok": false,
							"error": "You can't pin messages here."}));
						return;
					}
					let request = OWN_REQUESTS + self.next_request();
					self.command(Command::Pin { request, channel, message, pinned });
				}
			}
			"leave_server" => {
				if let Some(guild) = parse_id(&request["server"]) {
					match self.state.leave_server(guild) {
						Some(command) => self.command(command),
						None => {
							let error = self.state.leave_server_reason(guild).unwrap_or("Try again in a moment.");
							out(json!({"event": "leave_failed", "server": id(guild), "error": error}));
						}
					}
				}
			}
			"leave_group" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let request = self.next_request();
					self.command(Command::GroupAction { action: client_core::group_actions::Action::Leave(channel), request });
				}
			}
			"delete" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					self.command(Command::Delete { channel, message });
				}
			}
			// {channel, path, text?}: one file chosen in the file dialog, with its caption
			"send_file" => {
				let (Some(channel), Some(path)) = (parse_id(&request["channel"]), request["path"].as_str()) else { return };
				let Some(session) = &self.session else { return };
				let uploads = session.connection.uploads.clone();
				let content = request["text"].as_str().unwrap_or("").to_owned();
				let nonce = request_nonce(&request);
				let path = std::path::PathBuf::from(path);
				self.voice_runtime.spawn(async move {
					let source = match discord_api::upload::Source::inspect(path).await {
						Ok(source) => source,
						Err(message) => {
							out(json!({"event": "send_result", "channel": channel.to_string(), "nonce": nonce, "ok": false, "error": message}));
							return;
						}
					};
					let (progress, mut status) = tokio_watch::channel(discord_api::upload::Status::Preparing);
					let (cancel, _) = tokio_watch::channel(false);
					let command = Command::Send { sticker: None, channel, content, nonce: nonce.clone(), reply: None };
					let request = uploads::UploadRequest { command, source: vec![source], progress, cancel };
					if uploads.send(request).await.is_err() {
						out(json!({"event": "send_result", "channel": channel.to_string(), "nonce": nonce, "ok": false, "error": "not connected"}));
						return;
					}
					// the progress until it's done: the message itself comes back as a message
					while status.changed().await.is_ok() {
						let now = status.borrow().clone();
						match now {
							discord_api::upload::Status::Failed(error) => {
								out(json!({"event": "send_result", "channel": channel.to_string(), "nonce": nonce, "ok": false, "error": error}));
								break;
							}
							discord_api::upload::Status::Uploading { sent, total } => {
								out(json!({"event": "upload_progress", "channel": channel.to_string(), "nonce": nonce, "sent": sent, "total": total}));
							}
							discord_api::upload::Status::Finished | discord_api::upload::Status::Cancelled => break,
							_ => {}
						}
					}
				});
			}
			"typing" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					self.command(Command::Typing { channel });
				}
			}
			"read" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					let request = self.next_request();
					self.command(Command::MarkRead { channel, message, request, manual: false, mention_count: None });
				}
			}
			// "Mark Conversation As Unread": read only up to before this message; a private
			// conversation counts one message
			"unread" => {
				if let (Some(channel), Some(message)) = (parse_id(&request["channel"]), parse_id(&request["message"])) {
					if message.0 == 0 {
						return;
					}
					let private = self.state.channel(channel).is_some_and(|c| c.guild.is_none());
					let request = self.next_request();
					self.command(Command::MarkRead {
						channel,
						message: Id(message.0 - 1),
						request,
						manual: true,
						mention_count: private.then_some(1),
					});
				}
			}
			// the Contacts menu: a friend's name here ("" for their own), blocking, removing
			"rename_contact" => {
				if let Some(user) = parse_id(&request["user"]) {
					let name = request["name"].as_str().unwrap_or("").trim().to_owned();
					let command = self.state.set_friend_nickname(user, name);
					self.act(command, "They can't be renamed now. A name is at most 32 characters.");
				}
			}
			"rename_group" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					let name = request["name"].as_str().unwrap_or("").trim().to_owned();
					let command = self.state.edit_group(channel, Some(name), Patch::Absent);
					self.act(command, "This group can't be renamed now.");
				}
			}
			"block" => {
				if let Some(user) = parse_id(&request["user"]) {
					let command = self.state.set_user_blocked(user, request["blocked"].as_bool().unwrap_or(true));
					self.act(command, "That can't be done now. Try again in a moment.");
				}
			}
			"remove_friend" => {
				if let Some(user) = parse_id(&request["user"]) {
					let command = self.state.remove_friend(user);
					self.act(command, "They can't be removed now. Try again in a moment.");
				}
			}
			// calls: {channel} — a direct or group conversation rings its people; a server's
			// voice channel is joined
			"call" => {
				if let Some(channel) = parse_id(&request["channel"]) {
					// joining a call that's going on rings nobody
					let joining = request["join"].as_bool() == Some(true) || self.state.voice.has_dm_call(channel);
					let ring = !joining && self.state.channel(channel).is_some_and(|c| c.guild.is_none());
					match self.state.start_call(channel, ring) {
						Some(command) => self.voice_command(command),
						None => out(json!({"event": "call_failed", "message": "This conversation can't be called now."})),
					}
				}
			}
			"answer" => {
				if let Some(channel) = parse_id(&request["channel"]).or(self.state.voice.incoming) {
					// Discord holds one call at a time: another one ends first
					let live = self
						.state
						.voice
						.active
						.as_ref()
						.filter(|call| call.phase != client_core::voice::Phase::Failed)
						.map(|call| (call.channel, call.request));
					if let Some(from) = live {
						if from.0 != channel {
							// (the present call isn't given up for one that has gone or can't be joined)
							let there = self.state.voice.incoming == Some(channel) || self.state.voice.has_dm_call(channel);
							if !there || !self.state.can_call(channel) || self.state.call_full(channel).is_some() {
								out(json!({"event": "call_failed", "message": "This call can't be answered now."}));
								return;
							}
							if let Some(command) = self.state.leave_call() {
								self.voice_command(command);
							}
							self.switching = Some((channel, from, std::time::Instant::now()));
						}
					} else if let Some(command) = self.state.start_call(channel, false) {
						self.voice_command(command);
					}
				}
			}
			// a person's voice, for you only: {user, percent?: 0..200, muted?}. Taken up by the
			// call at once; the window remembers it and sends it again at the next sign-in
			"user_volume" => {
				if let Some(user) = parse_id(&request["user"]) {
					if let Some(percent) = request["percent"].as_u64() {
						let mut volumes = self.messaging.voice_user_volume_overrides();
						volumes.retain(|(other, _)| *other != user.0);
						// (the voice engine has 64 places; the oldest goes)
						if volumes.len() >= 64 {
							volumes.remove(0);
						}
						if percent != 100 {
							volumes.push((user.0, percent.min(200) as u16));
						}
						self.messaging.set_voice_user_volume_overrides(&volumes);
					}
					if let Some(muted) = request["muted"].as_bool() {
						let mut silenced = self.messaging.voice_user_mutes().to_vec();
						silenced.retain(|other| *other != user.0);
						if silenced.len() >= 64 {
							silenced.remove(0);
						}
						if muted {
							silenced.push(user.0);
						}
						self.messaging.set_voice_user_mutes(&silenced);
					}
					self.ctx.request_repaint();
				}
			}
			"decline" => {
				self.switching = None;
				if let Some(command) = self.state.decline_call() {
					self.voice_command(command);
				}
			}
			"hang_up" => {
				self.switching = None;
				if let Some(command) = self.state.leave_call() {
					self.voice_command(command);
				}
			}
			"mute" => {
				let muted = request["muted"].as_bool().unwrap_or(false);
				let deafened = request["deafened"].as_bool().unwrap_or(false);
				if let Some(command) = self.state.set_call_mute(muted, deafened) {
					self.voice_command(command);
				}
			}
			// your own status and mood: {status?: online|idle|dnd|invisible, mood?: text}
			"presence" => {
				let Some(session) = &self.session else { return };
				let mut presence = session.connection.account_presence.borrow().clone().unwrap_or_default();
				match request["status"].as_str() {
					Some("online") => presence.status = model::PresenceStatus::Online,
					Some("idle") => presence.status = model::PresenceStatus::Idle,
					Some("dnd") => presence.status = model::PresenceStatus::DoNotDisturb,
					Some("invisible") => presence.status = model::PresenceStatus::Invisible,
					_ => {}
				}
				if let Some(mood) = request["mood"].as_str() {
					presence.custom_status = mood.trim().chars().take(128).collect();
					presence.expires_at_ms = None;
				}
				if !presence.valid() {
					out(json!({"event": "presence_failed", "message": "A mood is at most 128 characters on one line."}));
					return;
				}
				// to the Gateway (friends see it now) and to the account's settings (it stays)
				let _ = session.connection.own_presence.send(presence.clone());
				session.connection.presence_edits.send_replace(Some(presence));
			}
			other => log(format!("unknown command {other:?}")),
		}
	}

	fn answer(&mut self, answer: Answer) {
		match answer {
			Answer::Step(Ok(Step::Token(secret))) => {
				self.mfa = None;
				self.connect(secret, true);
			}
			Answer::Step(Ok(Step::Mfa(challenge))) => {
				out(json!({"event": "mfa", "totp": challenge.totp, "sms": challenge.sms, "backup": challenge.backup}));
				self.mfa = Some(Arc::new(challenge));
			}
			Answer::Step(Ok(Step::Captcha(_))) => {
				out(json!({"event": "login_failed", "message": "Discord asked for a verification again; try once more."}))
			}
			Answer::Captcha(challenge, waiting) => {
				self.captcha = None;
				let wake = self.ctx.clone();
				match platform::captcha::CaptchaView::open_standalone(&challenge, false, None, move || wake.request_repaint()) {
					Ok(view) => {
						out(json!({"event": "captcha"}));
						self.captcha = Some(CaptchaWait { view, challenge, waiting });
					}
					Err(message) => out(json!({"event": "login_failed", "message": message})),
				}
			}
			Answer::Step(Err(message)) | Answer::Failed(message) => {
				out(json!({"event": "login_failed", "message": message}))
			}
			Answer::Token(secret) => {
				self.mfa = None;
				if let Some(task) = self.qr.take() {
					task.abort();
				}
				self.connect(secret, true);
			}
		}
	}

	/// QR sign-in: shows a code until a phone approves it, then exchanges its ticket.
	fn start_qr(&mut self) {
		if let Some(task) = self.qr.take() {
			task.abort();
		}
		let (api, answers) = (self.login.clone(), self.answers.clone());
		self.qr = Some(self.runtime.spawn(async move {
			use discord_gateway::remote_auth::{Progress, RemoteAuth, Stop};
			let auth = match tokio::task::spawn_blocking(RemoteAuth::new).await {
				Ok(Ok(auth)) => auth,
				_ => {
					out(json!({"event": "qr_stopped", "message": "Could not create a key for QR sign-in."}));
					return;
				}
			};
			let ticket = auth
				.approve(|progress| match progress {
					Progress::Code(url) => out(json!({"event": "qr", "url": url, "svg": qr_svg(&url)})),
					Progress::Scanned(account) => out(json!({
						"event": "qr_scanned",
						"name": account.as_ref().map(|account| account.name.clone()),
					})),
				})
				.await;
			let ticket = match ticket {
				Ok(ticket) => ticket,
				Err(stop) => {
					let message = match stop {
						Stop::Cancelled => "Declined on the phone.",
						Stop::Expired => "The code expired.",
						Stop::Failed(message) => message,
					};
					out(json!({"event": "qr_stopped", "message": message}));
					return;
				}
			};
			let mut solved: Option<client_core::captcha::Solved> = None;
			loop {
				match api.remote_auth(&ticket, solved.as_ref()).await {
					Ok(discord_api::login::Exchange::Encrypted(token)) => {
						match auth.open_token(&token) {
							Some(secret) => {
								let _ = answers.send(Answer::Token(secret)).await;
							}
							None => out(json!({"event": "qr_stopped", "message": "The answer could not be opened."})),
						}
						return;
					}
					// a person passes the verification in its window; then the exchange again
					Ok(discord_api::login::Exchange::Captcha(challenge)) => {
						let (send, receive) = tokio::sync::oneshot::channel();
						if answers.send(Answer::Captcha(challenge, CaptchaFor::Qr(send))).await.is_err() {
							return;
						}
						match tokio::time::timeout(client_core::captcha::LIFETIME, receive).await {
							Ok(Ok(answer)) => solved = Some(answer),
							_ => {
								out(json!({"event": "qr_stopped", "message": "The verification wasn't finished. Refresh the code to try again."}));
								return;
							}
						}
					}
					Err(error) => {
						out(json!({"event": "qr_stopped", "message": error.to_string()}));
						return;
					}
				}
			}
		}));
	}

	/// The verification window: its answer goes to what waits on it; closed, the sign-in stops.
	fn poll_captcha(&mut self) {
		let Some(wait) = &self.captcha else { return };
		let result = wait.view.poll();
		let closed = result.is_none() && wait.view.expired();
		if result.is_none() && !closed {
			return;
		}
		let wait = self.captcha.take().unwrap();
		match result {
			Some(Ok(solution)) => {
				let solved = client_core::captcha::Solved::new(wait.challenge, solution);
				out(json!({"event": "captcha_done"}));
				match wait.waiting {
					CaptchaFor::Qr(send) => {
						let _ = send.send(solved);
					}
					CaptchaFor::Password { login, password } => {
						let (api, answers) = (self.login.clone(), self.answers.clone());
						self.runtime.spawn(async move {
							let result = api.login(&login, &password, Some(&solved)).await.map_err(|error| error.to_string());
							let _ = answers.send(Answer::Step(result)).await;
						});
					}
				}
			}
			Some(Err(message)) => out(json!({"event": "login_failed", "message": message})),
			None => {
				let message = "The verification window was closed.";
				match wait.waiting {
					CaptchaFor::Qr(_) => out(json!({"event": "qr_stopped", "message": message})),
					CaptchaFor::Password { .. } => out(json!({"event": "login_failed", "message": message})),
				}
			}
		}
	}

	/// Everything the connection has to say, until its queues are empty.
	fn drain(&mut self) {
		if self.session.is_none() {
			// signed out: the meter lets go of the microphone
			self.meter = None;
			return;
		}
		let Some(session) = self.session.as_mut() else { return };
		let mut envelopes = Vec::new();
		while let Ok(envelope) = session.connection.events.try_recv() {
			envelopes.push(envelope);
		}
		while let Ok(envelope) = session.connection.typing.try_recv() {
			if let Event::Typing(signal) = &envelope.event {
				out(json!({"event": "typing", "channel": id(signal.channel), "user": id(signal.user)}));
			}
		}
		if session.connection.account_presence.has_changed().unwrap_or(false) {
			if let Some(presence) = session.connection.account_presence.borrow_and_update().clone() {
				let status = match presence.status {
					model::PresenceStatus::Online => "online",
					model::PresenceStatus::Idle => "idle",
					model::PresenceStatus::DoNotDisturb => "dnd",
					model::PresenceStatus::Invisible => "invisible",
				};
				out(json!({"event": "own_presence", "status": status, "mood": presence.custom_status}));
			}
		}
		// each event: to the window, past the voice engine (it takes the call's secrets
		// before the state reduces the event), then into the client state
		let mut failures = Vec::new();
		for mut envelope in envelopes {
			if let Some((user, _, _)) = envelope.event.ready_navigation() {
				if let Some(session) = self.session.as_mut() {
					session.user = Some(user.id);
				}
			}
			translate(&envelope.event);
			let arrived = match &envelope.event {
				Event::Message(message) => {
					Some((message.channel, message.id, self.state.mention_count(message.channel), message_json(&message)))
				}
				_ => None,
			};
			if let Some(failure) = self.voice.observe(&self.state, &mut envelope.event) {
				failures.push(failure);
			}
			self.state.apply(envelope);
			if let Some((channel, message, mentions, report)) = arrived {
				self.report_message(channel, message, mentions, report);
			}
		}
		for failure in failures {
			if let Some(command) = self.voice.fail_or_rejoin(&mut self.state, failure) {
				self.voice_command(command);
			}
		}
		// the voice engine's own work: audio devices, media, rejoins
		if let Some(command) = self.voice.poll(&self.voice_runtime, &mut self.state, &mut self.messaging, &self.ctx) {
			self.voice_command(command);
		}
		self.finish_switch();
		if std::mem::take(&mut self.voice.gateway_check) {
			if let Some(session) = &self.session {
				session.connection.reconnect();
			}
		}
		self.report_call();
		self.report_unread();
		self.report_people();
		self.report_friends();
		self.report_privacy();
		self.report_audio();
		self.poll_meter();
		self.report_members();
		self.report_profile();
		self.report_own();
		// servers seldom change (a join, a new channel); looked at twice a second
		self.beats += 1;
		if self.beats % 5 == 0 {
			self.report_servers();
			self.report_threads();
			self.report_stickers();
		}
		self.report_forum();
		self.report_opened();
		self.report_rooms();
		let Some(session) = self.session.as_mut() else { return };
		let ended = session.connection.terminal.borrow().clone();
		if let Some(failure) = ended {
			self.session = None;
			if failure == client_core::auth::Failure::Expired || failure == client_core::auth::Failure::InvalidCredential {
				let _ = platform::forget_session();
			}
			out(json!({"event": "signed_out", "reason": failure.label()}));
		}
	}
}

fn main() {
	let runtime = tokio::runtime::Builder::new_multi_thread().enable_all().build().expect("tokio runtime");
	// the voice engine runs its media on a runtime of its own, as in Serein's desktop app; it
	// lives as long as the program (leaving with process::exit, it is never dropped in async code)
	let voice_runtime = Arc::new(tokio::runtime::Builder::new_multi_thread().enable_all().build().expect("voice runtime"));
	// one more hold, outside the async code: the core (and its hold) goes away inside it
	let _voice_runtime_kept = voice_runtime.clone();
	let handle = runtime.handle().clone();
	runtime.block_on(async move {
		// The connection wakes "the window" through egui's repaint request; here that wakes this loop.
		let ctx = egui::Context::default();
		let wake = Arc::new(Notify::new());
		let woken = wake.clone();
		ctx.set_request_repaint_callback(move |_| woken.notify_one());

		let (proxy, proxy_receive) = tokio_watch::channel(Some(ApiProxy::Direct));
		let login = match LoginApi::new(proxy_receive) {
			Ok(login) => Arc::new(login),
			Err(error) => {
				log(format!("no login API: {error:?}"));
				return;
			}
		};
		voice::set_picture_tap(picture_tap());
		let (answers, mut answer_receive) = mpsc::channel(8);
		let mut core = Core {
			runtime: handle,
			ctx,
			proxy,
			login,
			mfa: None,
			session: None,
			generation: 0,
			requests: AtomicU64::new(0),
			qr: None,
			answers,
			voice_runtime,
			state: client_core::State::default(),
			voice: voice::Voice::default(),
			messaging: ui::MessagingUi::default(),
			last_call: String::new(),
			last_unread: String::new(),
			last_people: String::new(),
			last_friends: String::new(),
			last_privacy: String::new(),
			last_audio: String::new(),
			meter_wanted: false,
			meter: None,
			last_level: None,
			captcha: None,
			last_members: String::new(),
			last_profile: String::new(),
			last_servers: String::new(),
			last_own: String::new(),
			last_me: String::new(),
			beats: 0,
			last_rooms: String::new(),
			last_threads: String::new(),
			last_forum: String::new(),
			last_stickers: String::new(),
			stickers_wanted: false,
			opening: None,
			switching: None,
		};

		let mut lines = BufReader::new(tokio::io::stdin()).lines();
		// A slow beat as well, for a terminal state nothing woke the loop for.
		// a beat for the voice engine's timers (device opening, rejoins) and terminal states
		let mut beat = tokio::time::interval(std::time::Duration::from_millis(100));
		// the verification window's GTK loop, run from here while it's open
		let mut pump = tokio::time::interval(std::time::Duration::from_millis(20));
		loop {
			tokio::select! {
				line = lines.next_line() => match line {
					Ok(Some(line)) => {
						if line.trim().is_empty() { continue; }
						match serde_json::from_str::<Value>(&line) {
							Ok(request) => core.handle(request),
							Err(error) => log(format!("not JSON: {error}")),
						}
					}
					// the window is gone
					_ => break,
				},
				answer = answer_receive.recv() => {
					if let Some(answer) = answer { core.answer(answer); }
				}
				_ = wake.notified() => core.drain(),
				_ = beat.tick() => core.drain(),
				_ = pump.tick(), if core.captcha.is_some() => core.poll_captcha(),
			}
		}
	});
	// Leave without waiting for the connection's tasks to wind down.
	std::process::exit(0);
}

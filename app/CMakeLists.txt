cmake_minimum_required(VERSION 3.21)
project(dialtone LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Gui Quick Multimedia DBus)
# the conversation as Skype's own web page (Chromium), or drawn natively
option(DIALTONE_WEB_CHAT "Show conversations with Qt WebEngine" ON)
# floating panels (incoming call, notifications) stay on top as the desktop's own do
find_package(LayerShellQt REQUIRED)

add_executable(dialtone main.cpp core.cpp core.hpp phone.cpp phone.hpp)
target_link_libraries(dialtone PRIVATE Qt6::Gui Qt6::Quick Qt6::Multimedia Qt6::DBus LayerShellQt::Interface)
if(DIALTONE_WEB_CHAT)
    find_package(Qt6 REQUIRED COMPONENTS WebEngineQuick)
    target_link_libraries(dialtone PRIVATE Qt6::WebEngineQuick)
    target_compile_definitions(dialtone PRIVATE DIALTONE_WEB_CHAT)
endif()
# where the QML, the pictures and the chat style are: the source tree, or for a package the
# folder it installs them in
set(DIALTONE_DATA_DIR "${CMAKE_CURRENT_SOURCE_DIR}/.." CACHE STRING "Folder with app/qml, assets, chat-style and data")
target_compile_definitions(dialtone PRIVATE DIALTONE_PROJECT_DIR="${DIALTONE_DATA_DIR}")
# a package's core; empty: the one built in the source tree
set(DIALTONE_CORE_FILE "" CACHE STRING "Path of the installed dialtone-core")
target_compile_definitions(dialtone PRIVATE DIALTONE_CORE_FILE="${DIALTONE_CORE_FILE}")
# the name and icon of the program it looks like, whatever Preferences say
option(DIALTONE_SKYPE_NAME "Always use Skype's name and icon" OFF)
if(DIALTONE_SKYPE_NAME)
    target_compile_definitions(dialtone PRIVATE DIALTONE_SKYPE_NAME)
endif()

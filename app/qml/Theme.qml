// The fonts Skype 6 drew with on Mac OS X.
// Lucida Grande: Mac OS X's own, from Sea Lion's LucidaGrande.ttc (family ".Lucida Grande UI",
// listed as "System Font"); its Bold has the real, wider letters. The "Lucida Grande" family
// installed beside it has a Bold made at the Regular's widths, so bold text came out narrow.
// Helvetica Neue (the call's name and time, the chat): from assets/fonts when it is there, else
// Helvetica stands in.

pragma Singleton
import QtQuick

QtObject {
    readonly property var families: Qt.fontFamilies()
    readonly property string ui: families.indexOf("System Font") >= 0 ? ".Lucida Grande UI" : "Lucida Grande"
    readonly property string helvetica: "Helvetica"
    readonly property string helveticaNeue: families.indexOf("Helvetica Neue") >= 0 ? "Helvetica Neue" : "Helvetica"
}

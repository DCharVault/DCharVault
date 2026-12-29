pragma Singleton
import QtQuick 6.8
QtObject{
    id: root
    readonly property FontLoader _symbolLoader: FontLoader{
        source: "../assets/fonts/MaterialSymbolsRounded.ttf"
    }
    readonly property string family: _symbolLoader.name

    // sidebar
    readonly property string setting: "\ue8b8"
    readonly property string search: "\ue8b6"
    readonly property string newnote: "\ue89c"

    //editor toolbar
    readonly property string bold: "\ue238"
    readonly property string italic: "\ue23f"
    readonly property string underline: "\ue249"
    readonly property string strikethrough: "\ue257"
    readonly property string bulletlist: "\ue241"
    readonly property string numberedlist: "\ue242"
    readonly property string blockquote: "\ue244"
    readonly property string checkbox: "\ue834"
    readonly property string label: "\ue892"
    readonly property string fontcolor: "\ue23c"
    readonly property string inkhighlighter: "\uf82b"
    readonly property string formatclear: "\ue239"
    readonly property string trash: "\ue872"

    //footer
    readonly property string close: "\ue5cd"
    readonly property string findReplace: "\ue881"
    readonly property string arrowUp: "\ue316"
    readonly property string arrowDown: "\ue313"
    readonly property string edit: "\ue3c9"
}
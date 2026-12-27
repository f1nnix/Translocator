// Made by tokens/build.py from tokens.json; don't edit.

import Foundation

extension Island {
    public enum Window {
        /// Background seen round the host, and between two islands.
        public static let gap: CGFloat = 8
        /// Smallest window.
        public static let minWidth: CGFloat = 480
        /// Smallest window.
        public static let minHeight: CGFloat = 360
        /// Height of a panel's bar.
        public static let bar: CGFloat = 38
        /// Buttons begin this far down in a bar.
        public static let barTop: CGFloat = 5
        /// Middle of the close button, from the left and from the top; it never moves.
        public static let lightsCenter: CGFloat = 26
        /// Kept free for the three window buttons, from the window's edge; 0 in full screen.
        public static let lightsRoom: CGFloat = 86
        /// First sidebar, on the background.
        public static let sidebar: CGFloat = 212
        /// Narrowest first sidebar.
        public static let sidebarMin: CGFloat = 150
        /// Widest first sidebar.
        public static let sidebarMax: CGFloat = 400
        /// Second sidebar, inside the host.
        public static let list: CGFloat = 252
        /// Narrowest second sidebar.
        public static let listMin: CGFloat = 180
        /// Widest second sidebar.
        public static let listMax: CGFloat = 460
        /// Panel on the right.
        public static let inspector: CGFloat = 264
        /// The content never gets narrower while a sidebar can give way.
        public static let contentMin: CGFloat = 340
        /// The first sidebar shows in a window wider than this.
        public static let sidebarNeeds: CGFloat = 860
        /// The second sidebar shows in a window wider than this.
        public static let listNeeds: CGFloat = 560
        /// The inspector shows in a window wider than this.
        public static let inspectorNeeds: CGFloat = 700
        /// Width that catches the pointer between panels; the line in it is 1.
        public static let splitter: CGFloat = 9
        /// Settings.
        public static let sheetWidth: CGFloat = 620
        /// Settings.
        public static let sheetHeight: CGFloat = 560
    }

    public enum Radius {
        /// The host; also cards in a grid.
        public static let host: CGFloat = touch ? 0 : 10
        /// Menus, the format bar, the toast, the one filled button.
        public static let floating: CGFloat = 9
        /// The palette, the largest thing that floats.
        public static let palette: CGFloat = 12
        /// Callout, code, embed, file, table, theme swatch.
        public static let block: CGFloat = 8
        /// Rows.
        public static let row: CGFloat = touch ? 0 : 7
        /// Icon buttons, tabs, pills, fields.
        public static let control: CGFloat = 7
        /// An item inside a menu: the menu's 9 less some of its padding.
        public static let item: CGFloat = 6
        /// A key's chip in settings.
        public static let key: CGFloat = 5
        /// Checkbox, inline code, highlight, picture, rename field.
        public static let mark: CGFloat = 4
    }

    public enum Stroke {
        /// Host's border, lines between panels, borders of blocks and cards.
        public static let line: CGFloat = 1
        /// Border of what floats; lines between rows of a table.
        public static let hairline: CGFloat = 0.5
        /// Empty checkbox; a picked file.
        public static let check: CGFloat = 1.5
        /// Picked theme, drop line, caret.
        public static let picked: CGFloat = 2
    }

    public enum Row {
        /// Row of one line.
        public static let height: CGFloat = touch ? 46 : 28
        /// Row of two lines.
        public static let tall: CGFloat = touch ? 64 : 50
        /// A row's shade to the panel's edges, inside the host; on the background it is 0.
        public static let inset: CGFloat = touch ? 0 : 6
        /// Text of a two-line row, from the panel's edge.
        public static let text: CGFloat = 16
        /// Top of the first line.
        public static let firstTop: CGFloat = touch ? 10 : 7
        /// Height of the first line.
        public static let firstHeight: CGFloat = touch ? 22 : 18
        /// Top of the second line.
        public static let secondTop: CGFloat = touch ? 33 : 26
        /// Height of the second line.
        public static let secondHeight: CGFloat = touch ? 20 : 17
        /// Arrow's box, 16 wide, from the row's edge.
        public static let arrow: CGFloat = 6
        /// Icon's box from the row's edge.
        public static let icon: CGFloat = touch ? 16 : 22
        /// Width of the icon's box, the icon in its middle.
        public static let iconBox: CGFloat = touch ? 26 : 20
        /// Text of a row with an icon, from the row's edge.
        public static let label: CGFloat = touch ? 52 : 48
        /// Each level inside another.
        public static let indent: CGFloat = 16
        /// Number at the right, from the row's edge.
        public static let count: CGFloat = touch ? 16 : 10
        /// Strip of buttons under the first sidebar.
        public static let foot: CGFloat = 34
    }

    public enum Button {
        /// Icon button.
        public static let width: CGFloat = touch ? 44 : 28
        /// Icon button, tab, pill, field.
        public static let height: CGFloat = touch ? 36 : 26
        /// From one icon button to the next; in a file's strip on an iPhone too.
        public static let step: CGFloat = 30
        /// First and last button to the panel's edge.
        public static let edge: CGFloat = 8
        /// Sides of the one filled button.
        public static let pad: CGFloat = touch ? 18 : 14
        /// Top and bottom of the one filled button.
        public static let padY: CGFloat = touch ? 9 : 7
    }

    public enum Icon {
        /// Arrows that unfold, semibold; a pin; the cross of a tab and of a chip.
        public static let small: CGFloat = touch ? 12 : 9
        /// What kind a property is, before its name.
        public static let kind: CGFloat = touch ? 12 : 10
        /// In a row; in a menu at the caret 12.5 on an iPhone too.
        public static let row: CGFloat = touch ? 17 : 12.5
        /// In a bar, a strip, a banner, the format bar.
        public static let bar: CGFloat = touch ? 17 : 13
        /// In the palette's field.
        public static let field: CGFloat = touch ? 17 : 14
        /// In a card inside text.
        public static let card: CGFloat = 16
    }

    public enum Tab {
        /// Strip of tabs; there only with more than one.
        public static let strip: CGFloat = 32
        /// Widest tab, with its gap.
        public static let width: CGFloat = 200
        /// Between tabs.
        public static let gap: CGFloat = 4
        /// First tab to the edge.
        public static let inset: CGFloat = 6
        /// Tab in its strip.
        public static let top: CGFloat = 2
        /// Close button, 4 from the tab's top left, seen under the pointer.
        public static let close: CGFloat = 18
    }

    public enum Find {
        /// Find in the text.
        public static let bar: CGFloat = 38
        /// With replacing.
        public static let barTwo: CGFloat = 72
        /// Field to the edge; its text 8 further.
        public static let inset: CGFloat = 12
        /// Widest field.
        public static let fieldMax: CGFloat = 420
    }

    public enum Palette {
        /// At most, and 20 from the window's sides.
        public static let width: CGFloat = 600
        /// Its field.
        public static let head: CGFloat = touch ? 50 : 46
        /// Field and names, from its edge.
        public static let text: CGFloat = 44
        /// Row.
        public static let row: CGFloat = touch ? 44 : 32
        /// Row with a line of text found.
        public static let rowTall: CGFloat = touch ? 60 : 48
        /// Round the rows.
        public static let inset: CGFloat = 6
        /// Highest list.
        public static let listMax: CGFloat = 400
    }

    public enum Menu {
        /// Menu of our own at the caret.
        public static let width: CGFloat = 250
        /// Item.
        public static let row: CGFloat = 28
        /// Round the items.
        public static let pad: CGFloat = 5
        /// Highest.
        public static let max: CGFloat = 290
        /// From the caret.
        public static let away: CGFloat = 6
        /// Format bar; its buttons 30 by 26, one every 32.
        public static let bar: CGFloat = 34
    }

    public enum Toast {
        /// Sides; 9 above and below.
        public static let pad: CGFloat = 14
        /// From the window's bottom.
        public static let bottom: CGFloat = 22
        /// Widest.
        public static let max: CGFloat = 420
    }

    public enum Page {
        /// Widest line of text.
        public static let column: CGFloat = 620
        /// Column to the panel's edges, at least.
        public static let side: CGFloat = touch ? 18 : 40
        /// Above the title.
        public static let top: CGFloat = touch ? 20 : 40
        /// Free below the last line, at least; else 40% of the panel.
        public static let bottom: CGFloat = 120
        /// Title to the first block.
        public static let afterTitle: CGFloat = 14
        /// Above a heading of the first level.
        public static let above1: CGFloat = 30
        /// Second level.
        public static let above2: CGFloat = 26
        /// Third level and below.
        public static let above3: CGFloat = 20
        /// Below a heading.
        public static let afterHead: CGFloat = 8
        /// Between two blocks.
        public static let between: CGFloat = 10
        /// Between two items of a list.
        public static let inList: CGFloat = 2
        /// Each level of a list; also the room of its mark.
        public static let indent: CGFloat = 26
        /// Checkbox.
        public static let check: CGFloat = 14
        /// Dot of a list.
        public static let bullet: CGFloat = 6
        /// Text of a callout, code or quote from its edge.
        public static let blockX: CGFloat = 14
        /// The same above and below.
        public static let blockY: CGFloat = 10
        /// Bar of a quote, in the text's colour.
        public static let quote: CGFloat = 4
        /// Table's cell.
        public static let cellX: CGFloat = 10
        /// Table's cell.
        public static let cellY: CGFloat = 6
        /// Strip with a file's name.
        public static let strip: CGFloat = 36
    }

    public enum Base {
        /// Strip of pills over a table.
        public static let strip: CGFloat = touch ? 46 : 38
        /// Pill; its text and 18 wide.
        public static let pill: CGFloat = touch ? 32 : 24
        /// Names of the columns.
        public static let head: CGFloat = touch ? 34 : 28
        /// Row.
        public static let row: CGFloat = touch ? 44 : 32
        /// Cell's text to its edge.
        public static let cell: CGFloat = 8
        /// Card's text to its edge.
        public static let card: CGFloat = 10
    }

    public enum Text: String, CaseIterable, Sendable {
        /// Names in the first sidebar, items, fields, settings.
        case row
        /// The name of a thing: row of two lines, bar's title, first column, card's title.
        case rowStrong
        /// Second lines, tabs, pills, details at the right.
        case small
        /// Names of columns, group names in panels.
        case caption
        /// Counts, with digits of one width.
        case number
        /// The palette's field.
        case field
        /// The one filled button.
        case button
        /// Name of the app on its first screen; its line of text is 14.
        case welcome
        /// Text that is read. Line 1.6.
        case body
        /// Page's title: 2 bodies, line 1.26.
        case title
        /// 1.6 bodies, line 1.34.
        case head1
        /// 1.2 bodies, line 1.44.
        case head2
        /// Body and 1.
        case head3
        /// Body, stronger; also a callout's title, a table's head, bold in text.
        case head4
        /// Code: body less 2, line 1.54.
        case code

        public var size: CGFloat {
            switch self {
            case .row: touch ? 17 : 13
            case .rowStrong: touch ? 17 : 13
            case .small: touch ? 15 : 12
            case .caption: touch ? 13 : 11
            case .number: touch ? 15 : 12
            case .field: touch ? 17 : 15
            case .button: touch ? 17 : 14
            case .welcome: 26
            case .body: touch ? 16 : 15
            case .title: touch ? 32 : 30
            case .head1: touch ? 26 : 24
            case .head2: touch ? 19 : 18
            case .head3: touch ? 17 : 16
            case .head4: touch ? 16 : 15
            case .code: touch ? 14 : 13
            }
        }

        /// 400 regular, 500 medium, 600 semibold, 700 bold.
        public var weight: Int {
            switch self {
            case .row: 400
            case .rowStrong: 600
            case .small: 400
            case .caption: 500
            case .number: 400
            case .field: 400
            case .button: 500
            case .welcome: 600
            case .body: 400
            case .title: 700
            case .head1: 700
            case .head2: 600
            case .head3: 600
            case .head4: 600
            case .code: 400
            }
        }

        /// Height of a line, where it isn't the font's own.
        public var line: CGFloat? {
            switch self {
            case .body: touch ? 26 : 24
            case .title: touch ? 40 : 38
            case .head1: touch ? 34 : 32
            case .head2: touch ? 28 : 26
            case .head3: touch ? 26 : 24
            case .head4: touch ? 26 : 24
            case .code: touch ? 22 : 20
            default: nil
            }
        }
    }

    public enum Motion {
        /// Everything that changes place or size: panels, rows, blocks, tabs. A spring without a bounce.
        public static let move: Double = 0.21
        /// Caret and selection.
        public static let glide: Double = 0.13
        /// Caret while typing.
        public static let typing: Double = 0.08
        /// Shade under the pointer and under the picked row.
        public static let shade: Double = 0.08
        /// Colour, a text replaced by another, what goes away.
        public static let fade: Double = 0.1
        /// What floats comes.
        public static let appear: Double = 0.12
        /// The toast goes; the whole window changes its language.
        public static let leave: Double = 0.2
        /// Of `glide` and `typing`: fast at first, then slowing.
        public static let curve: [Double] = [0.16, 0.9, 0.3, 1]
    }

    public struct Shadow: Sendable {
        public var opacity: Double, radius: CGFloat, y: CGFloat
        /// Menus, format bar, toast.
        public static let menu = Shadow(opacity: 0.22, radius: 14, y: 5)
        /// The palette.
        public static let palette = Shadow(opacity: 0.25, radius: 30, y: 12)
        /// What is being dragged.
        public static let drag = Shadow(opacity: 0.25, radius: 10, y: 4)
    }

    /// How much of the second colour goes into the first: light, dark.
    enum Mix {
        static let floating: (Double, Double) = (0.6, 0.05)
        static let dim: (Double, Double) = (0.62, 0.57)
        static let dimContrast = 4.5, dimMost = 0.8
        static let faint: (Double, Double) = (0.35, 0.3)
        static let line: (Double, Double) = (0.15, 0.125)
        static let fill: (Double, Double) = (0.05, 0.05)
        static let row: (Double, Double) = (0.06, 0.07)
        static let rowHover: (Double, Double) = (0.033, 0.0385)
        static let picked: (Double, Double) = (0.15, 0.28)
        static let selection: (Double, Double) = (0.15, 0.2)
        static let highlight: (Double, Double) = (0.35, 0.32)
        static let background: (Double, Double) = (0.07, 0.18)
        static let facetInk: (Double, Double) = (0.25, 0)
        static let facetFill: (Double, Double) = (0.08, 0.13)
        static let marker = "#F2C421"
    }
}

extension Island.Theme {
    public static let facets = Island.Theme(id: "facets", name: "Facets",
        light: Seeds(host: "#FEFEFE", text: "#242129", accent: "#6B48D6", background: "#F4F3F6", highlight: "#FCE9BF", facets: ["#BF7A0A", "#D2601F", "#D9475A", "#C9459A", "#8D5BD9", "#625CDB"]),
        dark: Seeds(host: "#1C1B20", text: "#E6E3EB", accent: "#AD9BF7", background: "#151418", highlight: "#574521", facets: ["#E3B062", "#EC9468", "#EE838A", "#E48ABD", "#BB9BF2", "#9FA0F3"]))
    public static let pine = Island.Theme(id: "pine", name: "Pine",
        light: Seeds(host: "#FCFDFB", text: "#1E2A24", accent: "#2E7D5B", background: "#EBF0EC"),
        dark: Seeds(host: "#1D2522", text: "#DDE7E1", accent: "#6FC29B", background: "#161D1A"))
    public static let ice = Island.Theme(id: "ice", name: "Ice",
        light: Seeds(host: "#FFFFFE", text: "#1F2123", accent: "#1F86B8", background: "#EFEEEC", selection: "#DCECF4", highlight: "#FBEFB4"),
        dark: Seeds(host: "#222425", text: "#ECECEC", accent: "#5FB3DC", background: "#1C2023", selection: "#23343B", highlight: "#5C5226"))
    public static let paper = Island.Theme(id: "paper", name: "Paper", design: .serif, size: 16, line: 1.65, column: 600,
        light: Seeds(host: "#FBF8F1", text: "#33302A", accent: "#A0522D", background: "#EFEAE0"),
        dark: Seeds(host: "#262320", text: "#E6DFD3", accent: "#D89B6A", background: "#1E1B19"))
    public static let graphite = Island.Theme(id: "graphite", name: "Graphite",
        light: Seeds(host: "#FFFFFF", text: "#1C1C1E", accent: "#3A3A3C", background: "#F2F2F3", selection: "#E8E8EA"),
        dark: Seeds(host: "#1C1C1E", text: "#E8E8EA", accent: "#C7C7CC", background: "#141416", selection: "#33343A"))
    public static let night = Island.Theme(id: "night", name: "Night",
        light: Seeds(host: "#FAFBFF", text: "#24283B", accent: "#4C5FD5", background: "#E9ECF6"),
        dark: Seeds(host: "#1A1B26", text: "#C8D0F0", accent: "#8AA0F8", background: "#14151E"))
    public static let contrast = Island.Theme(id: "contrast", name: "Contrast",
        light: Seeds(host: "#FFFFFF", text: "#000000", accent: "#0050D0", background: "#ECECEC"),
        dark: Seeds(host: "#000000", text: "#FFFFFF", accent: "#66B3FF", background: "#101010"))

    /// The first is the standard one.
    public static let all: [Island.Theme] = [.facets, .pine, .ice, .paper, .graphite, .night, .contrast]
}

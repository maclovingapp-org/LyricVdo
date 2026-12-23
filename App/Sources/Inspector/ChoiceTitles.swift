import LyricCore

// Names shown for the model's choices.

extension LyricCore.Picture.Motion {
    var title: String {
        switch self {
        case .none: "None"
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        case .panLeft: "Pan left"
        case .panRight: "Pan right"
        case .panUp: "Pan up"
        case .panDown: "Pan down"
        }
    }
}
extension LyricCore.Picture.Transition {
    var title: String {
        switch self {
        case .cut: "Cut"
        case .dissolve: "Dissolve"
        case .fadeThroughBlack: "Fade through black"
        }
    }
}
extension LyricStyle.Layout {
    var title: String {
        switch self {
        case .single: "One line"
        case .scrolling: "Scrolling lines"
        case .wordBuild: "Words build up"
        case .wordSolo: "One word"
        }
    }
}
extension LyricStyle.Highlight {
    var title: String {
        switch self {
        case .line: "Whole line"
        case .word: "Word by word"
        case .sweep: "Karaoke fill"
        case .character: "Letter by letter"
        }
    }
}
extension LyricStyle.Entrance {
    var title: String {
        switch self {
        case .none: "None"
        case .fade: "Fade"
        case .rise: "Rise"
        case .zoom: "Zoom"
        case .blur: "Blur"
        }
    }
}
extension ScriptGroup {
    var title: String {
        switch self {
        case .bengali: "Bangla"
        case .devanagari: "Hindi"
        case .arabic: "Arabic, Urdu"
        }
    }
}
extension ExportSettings.Codec {
    var title: String {
        switch self {
        case .h264: "H.264 (MP4)"
        case .proRes422: "ProRes 422"
        case .proRes422HQ: "ProRes 422 HQ"
        case .proRes4444Overlay: "ProRes 4444, lyrics only"
        }
    }
}
extension ExportSettings.Quality {
    var title: String {
        switch self {
        case .standard: "Standard"
        case .high: "High"
        case .maximum: "Maximum"
        }
    }
}

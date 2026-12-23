import Foundation
import LyricCore

// For controls that edit one item. A field can write once more while its item is being deleted, so these never fail:
// reading falls back to the item as last shown, and writing to a deleted item does nothing.
extension EditorModel {
    public subscript(picture id: UUID, shown shown: Picture) -> Picture {
        get { self[picture: id] ?? shown }
        set { if self[picture: id] != nil { self[picture: id] = newValue } }
    }
    public subscript(card id: UUID, shown shown: TextCard) -> TextCard {
        get { self[card: id] ?? shown }
        set { if self[card: id] != nil { self[card: id] = newValue } }
    }
    public subscript(marker id: UUID, shown shown: Marker) -> Marker {
        get { self[marker: id] ?? shown }
        set { if self[marker: id] != nil { self[marker: id] = newValue } }
    }
    public subscript(songShown shown: Song) -> Song {
        get { song ?? shown }
        set { if song != nil { song = newValue } }
    }
}

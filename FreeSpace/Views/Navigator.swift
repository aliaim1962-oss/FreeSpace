import Observation
import SwiftUI

enum AppTab: Hashable { case photos, files, apps, trash }

enum PhotoRoute: Hashable { case category(PhotoCleaner.Category), swipes, compress }

enum TrashPart: Hashable { case photos, files }

/// Переходы между разделами, например из разбора свайпами сразу в корзину.
@MainActor
@Observable
final class Navigator {
    var tab = AppTab.photos {
        didSet {
            // Корзина открывается на той части, из которой в неё пришли.
            if tab == .trash, oldValue == .files { trashPart = .files }
            if tab == .trash, oldValue == .photos { trashPart = .photos }
        }
    }
    var trashPart = TrashPart.photos
    var photoPath: [PhotoRoute] = []

    func openTrash(_ part: TrashPart) {
        trashPart = part
        tab = .trash
    }

    func openSwipes(_ cleaner: PhotoCleaner) {
        photoPath = cleaner.state == .ready ? [.swipes] : []
        tab = .photos
    }

    /// Вызывается после закрытия разбора свайпами.
    func openTrashIfWanted(_ cleaner: PhotoCleaner) {
        guard cleaner.wantsReview else { return }
        cleaner.wantsReview = false
        openTrash(.photos)
    }
}

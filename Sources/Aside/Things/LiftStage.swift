import AsideCore
import SwiftUI

/// Shows a new photo, then lets its background fall away so only the object is left.
struct LiftStage: View {
    let name: String
    let photo: UIImage?
    let picture: Picture?
    let objectFrame: CGRect?
    let isLifted: Bool
    let level: Double
    let tilt: Double

    var body: some View {
        GeometryReader { space in
            let area = CGRect(origin: .zero, size: space.size)
            let whole = Self.fit(photo?.size ?? area.size, in: area)
            let start = objectFrame.map { part in
                CGRect(
                    x: whole.minX + part.minX * whole.width, y: whole.minY + part.minY * whole.height,
                    width: part.width * whole.width, height: part.height * whole.height
                )
            } ?? whole
            let end = Self.fit(picture?.image.size ?? area.size, in: area)
            let place = isLifted ? end : start
            ZStack(alignment: .topLeading) {
                if let photo {
                    Image(uiImage: photo).resizable()
                        .frame(width: whole.width, height: whole.height)
                        .clipShape(.rect(cornerRadius: 30))
                        .scaleEffect(isLifted ? 1.05 : 1)
                        .opacity(isLifted ? 0 : 1)
                        .offset(x: whole.minX, y: whole.minY)
                }
                ColourObject(name: name, picture: picture, level: isLifted ? level : 1, tilt: tilt)
                    .frame(width: place.width, height: place.height)
                    .offset(x: place.minX, y: place.minY)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(name.isEmpty ? "Your photo" : name)
    }

    private static func fit(_ size: CGSize, in area: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return area }
        let scale = min(area.width / size.width, area.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: area.midX - fitted.width / 2, y: area.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }
}

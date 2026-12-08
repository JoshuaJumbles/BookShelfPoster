import SwiftUI

/// Mark the four corners of the book face in a photo. The corners start
/// on whatever rectangle was detected and can be dragged into place.
struct StraightenView: View {
    let photo: UIImage
    let face: BookAsset.Face
    let onFinish: (UIImage?) -> Void

    @State private var quad = Quad.inset(0.15)
    @State private var isDetecting = true

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let frame = fittedFrame(in: geometry.size)
                ZStack(alignment: .topLeading) {
                    Image(uiImage: photo)
                        .resizable()
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                    outline(in: frame)
                    ForEach(Array(Quad.cornerKeyPaths.enumerated()), id: \.offset) { _, corner in
                        handle(for: corner, in: frame)
                    }
                }
            }
            .padding(24)
            .background(.black)
            .overlay(alignment: .bottom) {
                Text(isDetecting ? "Looking for the book…" : "Drag the corners to the edges of the \(face == .spine ? "spine" : "cover").")
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 12)
            }
            .navigationTitle(face == .spine ? "Straighten Spine" : "Straighten Cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(nil) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Photo", action: finish)
                }
            }
            .task {
                if let cgImage = photo.cgImage, let found = await PhotoProcessing.detectRectangle(in: cgImage) {
                    quad = found
                }
                isDetecting = false
            }
        }
    }

    private func fittedFrame(in available: CGSize) -> CGRect {
        let scale = min(available.width / photo.size.width, available.height / photo.size.height)
        let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
        return CGRect(x: (available.width - size.width) / 2, y: (available.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    private func position(_ unit: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + unit.x * frame.width, y: frame.minY + unit.y * frame.height)
    }

    private func outline(in frame: CGRect) -> some View {
        Path { path in
            path.addLines(quad.corners.map { position($0, in: frame) })
            path.closeSubpath()
        }
        .stroke(Color.yellow, lineWidth: 2)
        .background {
            Path { path in
                path.addLines(quad.corners.map { position($0, in: frame) })
                path.closeSubpath()
            }
            .fill(Color.yellow.opacity(0.12))
        }
    }

    private func handle(for corner: WritableKeyPath<Quad, CGPoint>, in frame: CGRect) -> some View {
        Circle()
            .fill(.yellow)
            .stroke(.black.opacity(0.5), lineWidth: 1)
            .frame(width: 26, height: 26)
            .padding(12)                      // a finger-sized target
            .contentShape(.circle)
            .position(position(quad[keyPath: corner], in: frame))
            .gesture(
                DragGesture(coordinateSpace: .local).onChanged { drag in
                    quad[keyPath: corner] = CGPoint(
                        x: min(max((drag.location.x - frame.minX) / frame.width, 0), 1),
                        y: min(max((drag.location.y - frame.minY) / frame.height, 0), 1)
                    )
                }
            )
            .accessibilityLabel("Corner handle")
    }

    private func finish() {
        guard let cgImage = photo.cgImage,
              let straightened = PhotoProcessing.straightened(cgImage, quad: quad) else {
            onFinish(nil)
            return
        }
        onFinish(UIImage(cgImage: straightened))
    }
}

// swift-runner: skip (manual: zsh tests/render_soft2_gallery.sh <out>)
// Draws the Soft 2 gallery (app/Soft2Gallery.swift) to light and dark PNGs with ImageRenderer. Compiles only the Soft 2
// files: no app, no engine, no data folder, nothing installed or started.
import AppKit
import SwiftUI

@main struct Soft2GalleryRender {
    @MainActor static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "app/build/soft2-gallery")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let r = ImageRenderer(content: Soft2Gallery(dark: dark))
            r.scale = 2
            guard let cg = r.cgImage else { fputs("render failed\n", stderr); exit(1) }
            let rep = NSBitmapImageRep(cgImage: cg)
            let url = out.appendingPathComponent("soft2-gallery-\(dark ? "dark" : "light").png")
            try rep.representation(using: .png, properties: [:])!.write(to: url)
            print("wrote \(url.path) \(cg.width)x\(cg.height)")
        }
    }
}

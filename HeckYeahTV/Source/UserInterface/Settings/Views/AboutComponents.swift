//
//  AboutComponents.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import CoreImage.CIFilterBuiltins

/// Facts shown in About.
enum AboutInfo {

    /// Placeholder address: it doesn't exist yet and must be created (or replaced) before release.
    static let supportEmail = "support@hellyer.multimedia.com"

    static var supportEmailURL: URL {
        URL(string: "mailto:\(supportEmail)")!
    }

    static let copyright = "© 2026 Hellyer Multimedia"

    /// For example "1.4 (20261206.1)".  The build number comes from the deploy script.
    static var version: String {
        let info = Bundle.main.infoDictionary
        let shortVersion = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(shortVersion) (\(build))"
    }
}

// MARK: - About

/// About: the app's icon, name and version, then Privacy Policy, Acknowledgements and Contact Support.
struct AboutSettingsContent: View {

    var body: some View {
        Section {
            AboutHeader()
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }

        Section {
            NavigationLink {
                DocumentScreen(title: "Privacy Policy", resource: "PrivacyPolicy2026", screenName: .privacyPolicy)
            } label: {
                SettingsRowLabel("Privacy Policy", systemImage: "lock")
            }
            .settingsLinkRow()

            NavigationLink {
                DocumentScreen(title: "Acknowledgements", resource: "Acknowledgements", screenName: .acknowledgements)
            } label: {
                SettingsRowLabel("Acknowledgements", systemImage: "heart")
            }
            .settingsLinkRow()

            ContactSupportRow()
        } footer: {
            Text(AboutInfo.copyright)
                .frame(maxWidth: .infinity)
        }
    }
}

/// The app icon, name and version, centered.
struct AboutHeader: View {

    private var iconSize: CGFloat {
#if os(tvOS)
        160
#else
        80
#endif
    }

    var body: some View {
        VStack(spacing: 8) {
            Image("AboutAppIcon")
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.22, style: .continuous))
                .accessibilityHidden(true)

            Text("Heck Yeah TV")
                .font(.title2)
                .bold()

            Text("Version \(AboutInfo.version)")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Contact Support

/// Contact Support.  iOS and macOS open a Mail draft.  tvOS has no Mail app, so it opens a screen with the address
/// and a QR code that starts the email on a phone.
struct ContactSupportRow: View {

    @Injected(\.analytics) private var analytics
    @Environment(\.openURL) private var openURL

    var body: some View {
#if os(tvOS)
        NavigationLink {
            ContactSupportScreen()
        } label: {
            SettingsRowLabel("Contact Support", systemImage: "envelope", subtitle: AboutInfo.supportEmail)
        }
#else
        Button {
            analytics.log(.supportContacted)
            openURL(AboutInfo.supportEmailURL)
        } label: {
            SettingsRowLabel("Contact Support", systemImage: "envelope", subtitle: AboutInfo.supportEmail)
        }
#endif
    }
}

#if os(tvOS)
/// The tvOS Contact Support screen: the address, and a QR code that opens a Mail draft on the phone that scans it.
struct ContactSupportScreen: View {

    @Injected(\.analytics) private var analytics

    var body: some View {
        VStack(spacing: 40) {
            Text("Contact Support")
                .font(.title2)
                .bold()

            Text(AboutInfo.supportEmail)
                .font(.title3)

            if let qrCode = QRCode.image(for: AboutInfo.supportEmailURL.absoluteString) {
                qrCode
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 320, height: 320)
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 24).fill(.settingsQRCodeBackground))
                    .accessibilityLabel("QR code for an email to \(AboutInfo.supportEmail)")
            }

            Text("Scan with your iPhone or iPad camera to write us an email.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Nothing here takes focus, which tvOS needs to show a screen, so the whole screen is focusable.
        .focusable()
        .onAppear {
            analytics.log(.supportContacted)
        }
    }
}

/// Makes QR codes with Core Image.
private enum QRCode {

    static func image(for text: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output, from: output.extent) else {
            return nil
        }
        return Image(decorative: cgImage, scale: 1)
    }
}
#endif

// MARK: - Documents

/// A Markdown document bundled with the app (Privacy Policy, Acknowledgements), as scrollable text.
///
/// Handles the Markdown these documents use: headings, paragraphs, bullets, quotes, code blocks, and inline bold and links.
/// On tvOS each block can take focus, which is what lets the remote scroll through the text.
struct DocumentScreen: View {

    let title: String
    /// The file name, without the `.md`.
    let resource: String
    let screenName: ScreenName

    @State private var blocks: [DocumentBlock] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(blocks) { block in
                    DocumentBlockView(block: block)
                }
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .settingsScreenBackground()
#if os(tvOS)
        // No title in the bar on tvOS: the bar is see-through there, so the text scrolled up behind it.  The document's
        // own first heading is the title, and it scrolls away with the text.
        .navigationTitle("")
#else
        .settingsNavigationTitle(title)
#endif
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .trackScreen(screenName)
        .onAppear(perform: load)
    }

    private func load() {
        guard blocks.isEmpty else { return }
        guard let url = Bundle.main.url(forResource: resource, withExtension: "md"),
              let markdown = try? String(contentsOf: url, encoding: .utf8) else {
            logError("Missing bundled document \(resource).md")
            blocks = [.init(kind: .paragraph, text: "This document couldn't be loaded.")]
            return
        }
        blocks = DocumentBlock.parse(markdown)
    }
}

/// One block of a Markdown document.
struct DocumentBlock: Identifiable {

    enum Kind {
        case heading1, heading2, heading3, paragraph, bullet, quote, code
    }

    let id = UUID()
    let kind: Kind
    let text: String

    /// Splits Markdown into blocks.  Lines of a paragraph are joined; a blank line ends it.  Code blocks are split at
    /// their blank lines, so a long license becomes several blocks (each small enough to scroll to on tvOS).
    static func parse(_ markdown: String) -> [DocumentBlock] {
        var blocks: [DocumentBlock] = []
        var paragraph: [String] = []
        var code: [String] = []
        var isInCode = false

        func flushParagraph() {
            if not(paragraph.isEmpty) {
                blocks.append(.init(kind: .paragraph, text: paragraph.joined(separator: " ")))
                paragraph = []
            }
        }
        func flushCode() {
            if code.contains(where: { not($0.trimmingCharacters(in: .whitespaces).isEmpty) }) {
                blocks.append(.init(kind: .code, text: code.joined(separator: "\n")))
            }
            code = []
        }

        for rawLine in markdown.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                if isInCode { flushCode() } else { flushParagraph() }
                isInCode.toggle()
                continue
            }
            if isInCode {
                if line.isEmpty { flushCode() } else { code.append(rawLine) }
                continue
            }

            if line.isEmpty {
                flushParagraph()
            } else if line.hasPrefix("### ") {
                flushParagraph()
                blocks.append(.init(kind: .heading3, text: String(line.dropFirst(4))))
            } else if line.hasPrefix("## ") {
                flushParagraph()
                blocks.append(.init(kind: .heading2, text: String(line.dropFirst(3))))
            } else if line.hasPrefix("# ") {
                flushParagraph()
                blocks.append(.init(kind: .heading1, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("- ") {
                flushParagraph()
                blocks.append(.init(kind: .bullet, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("> ") {
                flushParagraph()
                blocks.append(.init(kind: .quote, text: String(line.dropFirst(2))))
            } else {
                paragraph.append(line)
            }
        }
        flushParagraph()
        flushCode()
        return blocks
    }
}

private struct DocumentBlockView: View {

    let block: DocumentBlock

#if os(tvOS)
    @FocusState private var isFocused: Bool
#endif

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
#if os(tvOS)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(isFocused ? Color.settingsRowFocus : .clear))
            .focusable()
            .focused($isFocused)
#endif
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
            case .heading1:
                Text(inline(block.text)).font(.title).bold()
            case .heading2:
                Text(inline(block.text)).font(.title3).bold()
                    .padding(.top, 8)
            case .heading3:
                Text(inline(block.text)).font(.headline)
            case .paragraph:
                Text(inline(block.text))
            case .bullet:
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("•")
                    Text(inline(block.text))
                }
            case .quote:
                Text(inline(block.text))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 16)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(.secondary).frame(width: 3)
                    }
            case .code:
                Text(block.text)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
        }
    }

    /// Bold, italics and links within a line.
    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

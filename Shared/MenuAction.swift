import Foundation

/// Ayarlar penceresindeki "Ekle" menüsünde eylemleri gruplamak için.
enum ActionCategory: CaseIterable {
    case open, newDocument, copy, file

    var title: String {
        switch self {
        case .open: return Loc.s("Uygulamada Aç", "Open In")
        case .newDocument: return Loc.s("Yeni Belge", "New Document")
        case .copy: return Loc.s("Kopyala", "Copy")
        case .file: return Loc.s("Dosya İşlemleri", "File Actions")
        }
    }

    var symbol: String {
        switch self {
        case .open: return "arrow.up.forward.app"
        case .newDocument: return "doc.badge.plus"
        case .copy: return "doc.on.clipboard"
        case .file: return "wrench.and.screwdriver"
        }
    }
}

/// Sağ tık menüsündeki yerleşik eylemler.
/// Ham değerler ayar dosyasına yazılır: mevcut durumların adını değiştirmeyin, yenileri sona ekleyin.
enum MenuAction: String, CaseIterable, Codable {
    // 1.0 ile gelenler (varsayılan menü bunlardan oluşur)
    case terminal
    case vscode
    case copyPath
    case newDocx, newXlsx, newPptx, newTxt, newMd, newRtf, newEmpty

    // Sonradan eklenebilenler (varsayılan menüde yoklar; Ayarlar ▸ Ekle ile eklenir)
    case iterm, cursor, zed, sublime, textEdit
    case newPy, newSh, newJs, newTs, newHtml, newCss, newJson, newYaml, newCsv, newSwift, newIpynb, newTex, newGitignore
    case newFromClipboard
    case copyName, copyQuotedPath, copyFileURL
    case makeSymlink, makeExecutable, copySHA256
    // 1.1: varsayılan menüye de eklendi
    case cut, pasteHere

    var category: ActionCategory {
        switch self {
        case .terminal, .vscode, .iterm, .cursor, .zed, .sublime, .textEdit:
            return .open
        case .copyPath, .copyName, .copyQuotedPath, .copyFileURL, .copySHA256:
            return .copy
        case .makeSymlink, .makeExecutable, .cut, .pasteHere:
            return .file
        default:
            return .newDocument
        }
    }

    var title: String {
        switch self {
        case .terminal: return Loc.s("Burada Terminal Aç", "Open Terminal Here")
        case .vscode: return Loc.s("VS Code'da Aç", "Open in VS Code")
        case .iterm: return Loc.s("Burada iTerm Aç", "Open iTerm Here")
        case .cursor: return Loc.s("Cursor'da Aç", "Open in Cursor")
        case .zed: return Loc.s("Zed'de Aç", "Open in Zed")
        case .sublime: return Loc.s("Sublime Text'te Aç", "Open in Sublime Text")
        case .textEdit: return Loc.s("Metin Düzenleyici'de Aç", "Open in TextEdit")

        case .copyPath: return Loc.s("Yolu Kopyala", "Copy Path")
        case .copyName: return Loc.s("Adı Kopyala", "Copy Name")
        case .copyQuotedPath: return Loc.s("Yolu Terminal İçin Kopyala", "Copy Path for Terminal")
        case .copyFileURL: return Loc.s("Dosya URL'sini Kopyala", "Copy File URL")
        case .copySHA256: return Loc.s("SHA-256 Özetini Kopyala", "Copy SHA-256 Checksum")

        case .makeSymlink: return Loc.s("Sembolik Bağ Oluştur", "Make Symbolic Link")
        case .makeExecutable: return Loc.s("Çalıştırılabilir Yap", "Make Executable")
        case .cut: return Loc.s("Kes", "Cut")
        case .pasteHere: return Loc.s("Buraya Yapıştır", "Paste Here")

        case .newDocx: return Loc.s("Word Belgesi (.docx)", "Word Document (.docx)")
        case .newXlsx: return Loc.s("Excel Çalışma Kitabı (.xlsx)", "Excel Workbook (.xlsx)")
        case .newPptx: return Loc.s("PowerPoint Sunusu (.pptx)", "PowerPoint Presentation (.pptx)")
        case .newTxt: return Loc.s("Metin Belgesi (.txt)", "Text Document (.txt)")
        case .newMd: return "Markdown (.md)"
        case .newRtf: return Loc.s("Zengin Metin (.rtf)", "Rich Text (.rtf)")
        case .newEmpty: return Loc.s("Boş Dosya", "Empty File")
        case .newPy: return Loc.s("Python Betiği (.py)", "Python Script (.py)")
        case .newSh: return Loc.s("Kabuk Betiği (.sh)", "Shell Script (.sh)")
        case .newJs: return "JavaScript (.js)"
        case .newTs: return "TypeScript (.ts)"
        case .newHtml: return Loc.s("HTML Sayfası (.html)", "HTML Page (.html)")
        case .newCss: return Loc.s("CSS Stil Dosyası (.css)", "CSS Stylesheet (.css)")
        case .newJson: return "JSON (.json)"
        case .newYaml: return "YAML (.yaml)"
        case .newCsv: return Loc.s("CSV Tablosu (.csv)", "CSV Table (.csv)")
        case .newSwift: return Loc.s("Swift Dosyası (.swift)", "Swift File (.swift)")
        case .newIpynb: return Loc.s("Jupyter Not Defteri (.ipynb)", "Jupyter Notebook (.ipynb)")
        case .newTex: return Loc.s("LaTeX Belgesi (.tex)", "LaTeX Document (.tex)")
        case .newGitignore: return ".gitignore"
        case .newFromClipboard: return Loc.s("Panodan Dosya Oluştur", "New File from Clipboard")
        }
    }

    /// Ayarlar penceresinde gösterilen kısa açıklama.
    var help: String? {
        switch self {
        case .copyQuotedPath: return Loc.s("Boşluklu yollar için tırnaklı, kabuğa yapıştırmaya hazır.",
                                           "Quoted, ready to paste into a shell (safe with spaces).")
        case .copySHA256: return Loc.s("Seçili dosyaların SHA-256 özetini panoya kopyalar.",
                                       "Copies the SHA-256 checksum of the selected files.")
        case .makeSymlink: return Loc.s("Seçili öğelere aynı klasörde sembolik bağ oluşturur.",
                                        "Creates a symbolic link to each selected item in the same folder.")
        case .makeExecutable: return Loc.s("Seçili dosyalara çalıştırma izni (chmod +x) verir.",
                                           "Adds execute permission (chmod +x) to the selected files.")
        case .newFromClipboard: return Loc.s("Panodaki görseli .png, metni .txt olarak kaydeder.",
                                             "Saves an image on the clipboard as .png, or text as .txt.")
        case .cut: return Loc.s("Seçili öğeleri taşımak için işaretler; Buraya Yapıştır ile hedef klasöre taşınır.",
                                "Marks the selected items for moving; Paste Here moves them to the target folder.")
        case .pasteHere: return Loc.s("Kesilen öğeleri taşır, kopyalanan dosyaları kopyalar.",
                                      "Moves cut items, or copies copied files, into this folder.")
        case .newGitignore: return Loc.s("Gizli dosyadır; Finder'da görmek için ⇧⌘. kullanın.",
                                         "Hidden file; press ⇧⌘. in Finder to see it.")
        default: return nil
        }
    }

    var symbol: String {
        switch self {
        case .terminal: return "terminal"
        case .vscode: return "chevron.left.forwardslash.chevron.right"
        case .iterm: return "terminal.fill"
        case .cursor: return "cursorarrow.rays"
        case .zed: return "z.square"
        case .sublime: return "s.square"
        case .textEdit: return "square.and.pencil"

        case .copyPath: return "doc.on.clipboard"
        case .copyName: return "textformat"
        case .copyQuotedPath: return "text.quote"
        case .copyFileURL: return "link"
        case .copySHA256: return "checkmark.seal"

        case .makeSymlink: return "link.badge.plus"
        case .makeExecutable: return "bolt.circle"
        case .cut: return "scissors"
        case .pasteHere: return "list.clipboard"

        case .newDocx: return "doc.text"
        case .newXlsx: return "tablecells"
        case .newPptx: return "play.rectangle"
        case .newTxt: return "doc.plaintext"
        case .newMd: return "number"
        case .newRtf: return "doc.richtext"
        case .newEmpty: return "doc"
        case .newPy: return "p.square"
        case .newSh: return "dollarsign.square"
        case .newJs: return "j.square"
        case .newTs: return "t.square"
        case .newHtml: return "globe"
        case .newCss: return "paintbrush"
        case .newJson: return "curlybraces"
        case .newYaml: return "list.bullet.indent"
        case .newCsv: return "tablecells.badge.ellipsis"
        case .newSwift: return "swift"
        case .newIpynb: return "text.book.closed"
        case .newTex: return "function"
        case .newGitignore: return "eye.slash"
        case .newFromClipboard: return "clipboard"
        }
    }

    /// "…'da Aç" eylemleri için hedef uygulama. Yüklü değilse eylem menüde gösterilmez.
    var appBundleID: String? {
        switch self {
        case .terminal: return "com.apple.Terminal"
        case .vscode: return "com.microsoft.VSCode"
        case .iterm: return "com.googlecode.iterm2"
        case .cursor: return "com.todesktop.230313mzl4w4u92"
        case .zed: return "dev.zed.Zed"
        case .sublime: return "com.sublimetext.4"
        case .textEdit: return "com.apple.TextEdit"
        default: return nil
        }
    }

    /// Yeni belge eylemleri için şablon; diğerleri için nil.
    var template: DocTemplate? {
        switch self {
        case .newDocx: return DocTemplate(ext: "docx", resource: "Blank")
        // Excel şablonundaki sayfa adı dile göre: "Sayfa1" / "Sheet1".
        case .newXlsx: return DocTemplate(ext: "xlsx", resource: Loc.resolved == .tr ? "Blank" : "Blank-en")
        case .newPptx: return DocTemplate(ext: "pptx", resource: "Blank")
        case .newTxt: return DocTemplate(ext: "txt")
        case .newMd: return DocTemplate(ext: "md", content: "# \(Loc.s("Başlık", "Title"))\n\n")
        case .newRtf: return DocTemplate(ext: "rtf",
                                         content: "{\\rtf1\\ansi\\ansicpg1254\\cocoartf2580\n{\\fonttbl\\f0\\fswiss Helvetica;}\n\\f0\\fs24 \n}")
        case .newEmpty: return DocTemplate(ext: "")
        case .newPy: return DocTemplate(ext: "py", content: """
            #!/usr/bin/env python3


            def main():
                pass


            if __name__ == "__main__":
                main()

            """, executable: true)
        case .newSh: return DocTemplate(ext: "sh", content: """
            #!/usr/bin/env bash
            set -euo pipefail


            """, executable: true)
        case .newJs: return DocTemplate(ext: "js")
        case .newTs: return DocTemplate(ext: "ts")
        case .newHtml: return DocTemplate(ext: "html", content: """
            <!doctype html>
            <html lang="\(Loc.resolved == .tr ? "tr" : "en")">
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1">
              <title>\(Loc.s("Başlık", "Title"))</title>
            </head>
            <body>

            </body>
            </html>

            """)
        case .newCss: return DocTemplate(ext: "css")
        case .newJson: return DocTemplate(ext: "json", content: "{\n  \n}\n")
        case .newYaml: return DocTemplate(ext: "yaml")
        case .newCsv: return DocTemplate(ext: "csv")
        case .newSwift: return DocTemplate(ext: "swift", content: "import Foundation\n\n")
        case .newIpynb: return DocTemplate(ext: "ipynb", content: """
            {
             "cells": [
              {"cell_type": "code", "execution_count": null, "id": "c0", "metadata": {}, "outputs": [], "source": []}
             ],
             "metadata": {
              "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
              "language_info": {"name": "python"}
             },
             "nbformat": 4,
             "nbformat_minor": 5
            }

            """)
        case .newTex: return DocTemplate(ext: "tex", content: """
            \\documentclass{article}
            \\usepackage[utf8]{inputenc}
            \\usepackage[T1]{fontenc}

            \\title{\(Loc.s("Başlık", "Title"))}
            \\begin{document}
            \\maketitle


            \\end{document}

            """)
        case .newGitignore: return DocTemplate(ext: "", content: ".DS_Store\n", fixedName: ".gitignore")
        default: return nil
        }
    }

    /// Uygulamanın bilinen tüm paket kimlikleri (ör. Sublime Text 4 ve 3); ilk bulunan kullanılır.
    var appBundleIDs: [String] {
        switch self {
        case .sublime: return ["com.sublimetext.4", "com.sublimetext.3"]
        default: return appBundleID.map { [$0] } ?? []
        }
    }

    /// NSMenuItem etiketi. Finder Sync menü öğelerini kopyaladığı için yalnızca `tag` güvenle taşınır.
    var tag: Int { 1000 + MenuAction.allCases.firstIndex(of: self)! }

    init?(tag: Int) {
        let i = tag - 1000
        guard MenuAction.allCases.indices.contains(i) else { return nil }
        self = MenuAction.allCases[i]
    }
}

/// Yeni belge şablonu.
struct DocTemplate {
    let ext: String
    var content: String = ""
    /// Uzantı paketindeki hazır şablon dosyası (Templates/ klasörü). Varsa `content` yerine kopyalanır.
    var resource: String? = nil
    /// Oluşturulunca çalıştırma izni (755) verilsin mi (betikler için).
    var executable: Bool = false
    /// Sabit dosya adı (ör. ".gitignore"). Varsa numaralandırılmaz; dosya zaten varsa yalnızca gösterilir.
    var fixedName: String? = nil
}

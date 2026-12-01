import AppKit

// Mode test : WhyApp --transcribe a.opus b.opus ... (affiche duree, temps, texte)
if let i = CommandLine.arguments.firstIndex(of: "--transcribe") {
    let files = CommandLine.arguments[(i + 1)...]
    let done = DispatchSemaphore(value: 0)
    Task {
        for path in files {
            let start = Date()
            do {
                let text = try await Transcriber.shared.transcribe(Data(contentsOf: URL(fileURLWithPath: path)))
                print(String(format: "%@\t%.2fs\t%@", (path as NSString).lastPathComponent, Date().timeIntervalSince(start), text))
            } catch {
                print("\((path as NSString).lastPathComponent)\tERREUR \(error)")
            }
        }
        done.signal()
    }
    done.wait()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

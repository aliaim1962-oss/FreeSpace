import sys
p=sys.argv[1]+'/FreeSpace/Services/PhotoCleaner.swift'; s=open(p).read()
s=s.replace("{ [weak self] stage, detail, fraction in\n","{ [weak self] stage, detail, fraction in\n            BenchLog.note(\"\\(stage)\")\n",1)
s=s.replace("        let result = await task.value\n","        let result = await task.value\n        BenchLog.note(\"end\")\n",1)
s=s.replace("        state = .scanning(stage: .read, detail: \"жду","        BenchLog.note(\"tap\")\n        state = .scanning(stage: .read, detail: \"жду",1)
s+='''
enum BenchLog {
    nonisolated(unsafe) static var last = ""
    static let lock = NSLock()
    static func note(_ s: String) {
        lock.withLock {
            guard s != last else { return }
            last = s
            let line = "\\(Date().timeIntervalSince1970) \\(s)\\n"
            let url = URL.documentsDirectory.appending(path: "bench.txt")
            let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try? (old + line).write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
'''
open(p,'w').write(s)
p=sys.argv[1]+'/FreeSpace/Views/PhotosView.swift'; s=open(p).read()
s=s.replace('''        .sheet(isPresented: $isShowingHelp)''','''        .task { if UserDefaults.standard.bool(forKey: "benchScan") { await cleaner.scan() } }
        .sheet(isPresented: $isShowingHelp)''',1)
open(p,'w').write(s)

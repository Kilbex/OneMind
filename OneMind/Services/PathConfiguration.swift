import Foundation

enum PathConfiguration {
    static let projectRoot: URL = {
        if let root = ProcessInfo.processInfo.environment["ONEMIND_PROJECT_ROOT"],
           root.hasPrefix("/") {
            return URL(fileURLWithPath: root, isDirectory: true).standardizedFileURL
        }

        // build.sh places the app under build/Build/Products/Release in the checkout.
        let appDirectory = Bundle.main.bundleURL.deletingLastPathComponent()
        var directory = appDirectory
        while directory.path != "/" {
            let project = directory.appendingPathComponent("OneMind.xcodeproj/project.pbxproj")
            if FileManager.default.fileExists(atPath: project.path) {
                return directory
            }
            directory.deleteLastPathComponent()
        }
        return appDirectory
    }()

    static var modelsDir: URL {
        projectRoot.appendingPathComponent("Models")
    }

    static var libsDir: URL {
        projectRoot.appendingPathComponent("Libs")
    }

    static var scriptsDir: URL {
        projectRoot.appendingPathComponent("Scripts")
    }

    static var venvPython: URL {
        projectRoot.appendingPathComponent(".venv/bin/python3")
    }

    static var whisperModel: URL {
        modelsDir.appendingPathComponent("whisper/ggml-large-v3-turbo.bin")
    }

    static var qwenModel: URL {
        modelsDir.appendingPathComponent("qwen")
    }

    static var whisperBinary: URL {
        libsDir.appendingPathComponent("whisper.cpp/build/bin/whisper-cli")
    }

    static var kokoroModel: URL {
        modelsDir.appendingPathComponent("kokoro")
    }

    static var qwenInstalled: Bool {
        ["config.json", "model.safetensors", "tokenizer.json", "tokenizer_config.json"]
            .allSatisfy { FileManager.default.fileExists(atPath: qwenModel.appendingPathComponent($0).path) }
    }

    static var kokoroInstalled: Bool {
        ["config.json", "kokoro-v1_0.pth", "voices/af_heart.pt", "voices/zf_xiaoxiao.pt"]
            .allSatisfy { FileManager.default.fileExists(atPath: kokoroModel.appendingPathComponent($0).path) }
    }
}

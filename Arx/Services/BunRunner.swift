import Foundation

struct BunMessage {
    let text: String
    let type: ConsoleMessageType
}

class BunRunner {
    private let tsxFile: TSXFile
    private let onMessage: (BunMessage) -> Void
    private var process: Process?
    private var tempDirectory: URL?
    private let fileManager = FileManager.default
    private var bunPath: String?
    private var processEnv: [String: String] = [:]

    init(tsxFile: TSXFile, onMessage: @escaping (BunMessage) -> Void) {
        self.tsxFile = tsxFile
        self.onMessage = onMessage
    }

    func start() {
        // Find Bun
        guard let foundBunPath = findBun() else {
            onMessage(BunMessage(text: "Bun not found. Install it with: curl -fsSL https://bun.sh/install | bash", type: .error))
            return
        }

        bunPath = foundBunPath

        // Set up environment with bun in PATH
        let bunDir = URL(fileURLWithPath: foundBunPath).deletingLastPathComponent().path
        processEnv = ProcessInfo.processInfo.environment
        processEnv["PATH"] = "\(bunDir):\(processEnv["PATH"] ?? "/usr/bin:/bin")"

        onMessage(BunMessage(text: "Found Bun at: \(foundBunPath)", type: .info))

        // Create temp project
        do {
            try setupTempProject()
        } catch {
            onMessage(BunMessage(text: "Failed to setup project: \(error.localizedDescription)", type: .error))
            return
        }

        guard let tempDir = tempDirectory else { return }

        // Install dependencies
        onMessage(BunMessage(text: "Installing dependencies...", type: .info))

        let installProcess = Process()
        installProcess.executableURL = URL(fileURLWithPath: bunPath!)
        installProcess.arguments = ["install"]
        installProcess.currentDirectoryURL = tempDir
        installProcess.environment = processEnv

        let installPipe = Pipe()
        installProcess.standardOutput = installPipe
        installProcess.standardError = installPipe

        do {
            try installProcess.run()
            installProcess.waitUntilExit()
        } catch {
            onMessage(BunMessage(text: "Failed to install dependencies: \(error.localizedDescription)", type: .error))
            return
        }

        // Start dev server
        onMessage(BunMessage(text: "Starting dev server...", type: .info))

        let process = Process()
        process.executableURL = URL(fileURLWithPath: bunPath!)
        process.arguments = ["run", "dev"]
        process.currentDirectoryURL = tempDir
        process.environment = processEnv

        // Create a new process group so we can kill all child processes
        process.qualityOfService = .userInitiated

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let output = String(data: data, encoding: .utf8) else { return }

            DispatchQueue.main.async {
                self?.handleOutput(output)
            }
        }

        do {
            try process.run()
            self.process = process

            // Store the PID for cleanup
            onMessage(BunMessage(text: "Server PID: \(process.processIdentifier)", type: .info))
        } catch {
            onMessage(BunMessage(text: "Failed to start server: \(error.localizedDescription)", type: .error))
        }
    }

    func stop() {
        // Kill the process group to ensure child processes (vite) are also killed
        if let process = process, process.isRunning {
            let pid = process.processIdentifier
            // Kill the process group
            kill(-pid, SIGTERM)
            process.terminate()
            process.waitUntilExit()
        }
        process = nil

        // Cleanup temp directory
        if let tempDir = tempDirectory {
            try? fileManager.removeItem(at: tempDir)
            tempDirectory = nil
        }
    }

    private func findBun() -> String? {
        let paths = [
            "/usr/local/bin/bun",
            "\(NSHomeDirectory())/.bun/bin/bun",
            "/opt/homebrew/bin/bun"
        ]

        for path in paths {
            if fileManager.fileExists(atPath: path) {
                return path
            }
        }

        // Try which
        let whichProcess = Process()
        whichProcess.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        whichProcess.arguments = ["bun"]

        let pipe = Pipe()
        whichProcess.standardOutput = pipe

        try? whichProcess.run()
        whichProcess.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !path.isEmpty {
            return path
        }

        return nil
    }

    // Common packages that Claude artifacts often use
    private let knownPackages: [String: String] = [
        "recharts": "^2.12.0",
        "lucide-react": "^0.460.0",
        "framer-motion": "^11.0.0",
        "date-fns": "^3.0.0",
        "axios": "^1.6.0",
        "zustand": "^4.4.0",
        "clsx": "^2.1.0",
        "tailwind-merge": "^2.2.0",
        "@tanstack/react-query": "^5.0.0",
        "react-router-dom": "^6.21.0",
        "zod": "^3.22.0",
        "react-hook-form": "^7.49.0",
        "@hookform/resolvers": "^3.3.0",
        "uuid": "^9.0.0",
        "lodash": "^4.17.21",
        "d3": "^7.8.0",
        "three": "^0.160.0",
        "@react-three/fiber": "^8.15.0",
        "@react-three/drei": "^9.92.0",
    ]

    private func detectImports(in content: String) -> [String: String] {
        var detectedDeps: [String: String] = [:]

        for (packageName, version) in knownPackages {
            // Match: import ... from "package" or import ... from 'package'
            // Also match: import "package" or require("package")
            let patterns = [
                "from ['\"]\\(packageName)['\"/]",
                "import ['\"]\\(packageName)['\"]",
                "require\\(['\"]\\(packageName)['\"]\\)"
            ]

            for pattern in patterns {
                let regex = pattern.replacingOccurrences(of: "\\(packageName)", with: NSRegularExpression.escapedPattern(for: packageName))
                if content.range(of: regex, options: .regularExpression) != nil {
                    detectedDeps[packageName] = version
                    break
                }
            }
        }

        return detectedDeps
    }

    private func setupTempProject() throws {
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent("tsx-runner-\(UUID().uuidString)")
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        tempDirectory = tempDir

        // Copy file with correct extension (tsx or jsx)
        let fileExtension = tsxFile.url.pathExtension.lowercased()
        let appFileName = "App.\(fileExtension)"
        let destPath = tempDir.appendingPathComponent(appFileName)
        try fileManager.copyItem(at: tsxFile.url, to: destPath)

        // Read TSX content to detect dependencies
        let tsxContent = (try? String(contentsOf: tsxFile.url, encoding: .utf8)) ?? ""
        let detectedDeps = detectImports(in: tsxContent)

        if !detectedDeps.isEmpty {
            let depNames = detectedDeps.keys.joined(separator: ", ")
            onMessage(BunMessage(text: "Detected dependencies: \(depNames)", type: .info))
        }

        // Build dependencies JSON
        var allDeps: [String: String] = [
            "react": "^18.2.0",
            "react-dom": "^18.2.0"
        ]
        for (name, version) in detectedDeps {
            allDeps[name] = version
        }

        let depsJson = allDeps.map { "\"\($0.key)\": \"\($0.value)\"" }.joined(separator: ",\n    ")

        // Create package.json
        let packageJson = """
        {
          "name": "tsx-runner-preview",
          "private": true,
          "type": "module",
          "scripts": {
            "dev": "bunx --bun vite"
          },
          "dependencies": {
            \(depsJson)
          },
          "devDependencies": {
            "@types/react": "^18.2.0",
            "@types/react-dom": "^18.2.0",
            "@vitejs/plugin-react": "^4.2.0",
            "vite": "^5.0.0"
          }
        }
        """
        try packageJson.write(to: tempDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)

        // Create data directory for file storage (persists across runs, stored next to the original file)
        let dataDir = tsxFile.directory.appendingPathComponent(".tsx-runner-data")
        try? fileManager.createDirectory(at: dataDir, withIntermediateDirectories: true)

        // Create vite.config.ts with file API plugin
        let viteConfig = """
        import { defineConfig, Plugin } from 'vite'
        import react from '@vitejs/plugin-react'
        import fs from 'fs'
        import path from 'path'

        const DATA_DIR = '\(dataDir.path)'

        // Plugin to handle file storage API
        function fileStoragePlugin(): Plugin {
          return {
            name: 'file-storage',
            configureServer(server) {
              // List files
              server.middlewares.use('/api/files', (req, res, next) => {
                if (req.method === 'GET' && req.url === '/') {
                  try {
                    const files = fs.existsSync(DATA_DIR)
                      ? fs.readdirSync(DATA_DIR).filter(f => !f.startsWith('.'))
                      : [];
                    res.setHeader('Content-Type', 'application/json');
                    res.end(JSON.stringify(files));
                  } catch (e) {
                    res.statusCode = 500;
                    res.end('Error listing files');
                  }
                  return;
                }
                next();
              });

              // Read/Write/Delete files
              server.middlewares.use('/api/files/', (req, res, next) => {
                const filename = decodeURIComponent(req.url?.slice(1) || '');
                if (!filename || filename.includes('..')) {
                  res.statusCode = 400;
                  res.end('Invalid filename');
                  return;
                }

                const filepath = path.join(DATA_DIR, filename);

                if (req.method === 'GET') {
                  try {
                    if (fs.existsSync(filepath)) {
                      const content = fs.readFileSync(filepath, 'utf-8');
                      res.setHeader('Content-Type', 'text/plain');
                      res.end(content);
                    } else {
                      res.statusCode = 404;
                      res.end('Not found');
                    }
                  } catch (e) {
                    res.statusCode = 500;
                    res.end('Error reading file');
                  }
                } else if (req.method === 'POST') {
                  let body = '';
                  req.on('data', chunk => body += chunk);
                  req.on('end', () => {
                    try {
                      fs.mkdirSync(DATA_DIR, { recursive: true });
                      fs.writeFileSync(filepath, body, 'utf-8');
                      res.statusCode = 200;
                      res.end('OK');
                    } catch (e) {
                      res.statusCode = 500;
                      res.end('Error writing file');
                    }
                  });
                } else if (req.method === 'DELETE') {
                  try {
                    if (fs.existsSync(filepath)) {
                      fs.unlinkSync(filepath);
                    }
                    res.statusCode = 200;
                    res.end('OK');
                  } catch (e) {
                    res.statusCode = 500;
                    res.end('Error deleting file');
                  }
                } else {
                  next();
                }
              });
            }
          }
        }

        export default defineConfig({
          plugins: [react(), fileStoragePlugin()],
          server: {
            port: 5173,
            strictPort: false
          }
        })
        """
        try viteConfig.write(to: tempDir.appendingPathComponent("vite.config.ts"), atomically: true, encoding: .utf8)

        // Create index.html
        let indexHtml = """
        <!DOCTYPE html>
        <html lang="en">
          <head>
            <meta charset="UTF-8" />
            <meta name="viewport" content="width=device-width, initial-scale=1.0" />
            <title>Arx</title>
            <style>
              * { margin: 0; padding: 0; box-sizing: border-box; }
              body { font-family: system-ui, -apple-system, sans-serif; }
            </style>
          </head>
          <body>
            <div id="root"></div>
            <script type="module" src="/main.tsx"></script>
          </body>
        </html>
        """
        try indexHtml.write(to: tempDir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)

        // Create fileStorage utility for reading/writing files
        let fileStorageTs = """
        // File storage API for TSX Runner
        // Data is persisted to: \(dataDir.path)

        const DATA_DIR = '\(dataDir.path)';

        export interface FileStorage {
          read: (filename: string) => Promise<string | null>;
          write: (filename: string, content: string) => Promise<void>;
          readJSON: <T>(filename: string) => Promise<T | null>;
          writeJSON: <T>(filename: string, data: T) => Promise<void>;
          exists: (filename: string) => Promise<boolean>;
          remove: (filename: string) => Promise<void>;
          list: () => Promise<string[]>;
        }

        export const fileStorage: FileStorage = {
          async read(filename: string): Promise<string | null> {
            try {
              const response = await fetch(`/api/files/${encodeURIComponent(filename)}`);
              if (!response.ok) return null;
              return await response.text();
            } catch {
              return null;
            }
          },

          async write(filename: string, content: string): Promise<void> {
            await fetch(`/api/files/${encodeURIComponent(filename)}`, {
              method: 'POST',
              body: content,
            });
          },

          async readJSON<T>(filename: string): Promise<T | null> {
            const content = await this.read(filename);
            if (!content) return null;
            try {
              return JSON.parse(content) as T;
            } catch {
              return null;
            }
          },

          async writeJSON<T>(filename: string, data: T): Promise<void> {
            await this.write(filename, JSON.stringify(data, null, 2));
          },

          async exists(filename: string): Promise<boolean> {
            const content = await this.read(filename);
            return content !== null;
          },

          async remove(filename: string): Promise<void> {
            await fetch(`/api/files/${encodeURIComponent(filename)}`, {
              method: 'DELETE',
            });
          },

          async list(): Promise<string[]> {
            try {
              const response = await fetch('/api/files');
              if (!response.ok) return [];
              return await response.json();
            } catch {
              return [];
            }
          }
        };

        // Also provide a localStorage-like sync API using in-memory cache
        const cache: Record<string, string> = {};
        let cacheLoaded = false;

        async function loadCache() {
          if (cacheLoaded) return;
          const files = await fileStorage.list();
          for (const file of files) {
            const content = await fileStorage.read(file);
            if (content) cache[file] = content;
          }
          cacheLoaded = true;
        }

        export const storage = {
          getItem(key: string): string | null {
            return cache[key] ?? localStorage.getItem(key);
          },
          setItem(key: string, value: string): void {
            cache[key] = value;
            localStorage.setItem(key, value);
            // Async persist to file
            fileStorage.write(key + '.json', value).catch(() => {});
          },
          removeItem(key: string): void {
            delete cache[key];
            localStorage.removeItem(key);
            fileStorage.remove(key + '.json').catch(() => {});
          },
          clear(): void {
            Object.keys(cache).forEach(k => delete cache[k]);
            localStorage.clear();
          }
        };

        // Initialize cache on load
        loadCache();

        export default fileStorage;
        """
        try fileStorageTs.write(to: tempDir.appendingPathComponent("fileStorage.ts"), atomically: true, encoding: .utf8)

        // Create main.tsx that imports the user's component
        let mainTsx = """
        import React from 'react'
        import ReactDOM from 'react-dom/client'
        import App from './\(appFileName)'

        ReactDOM.createRoot(document.getElementById('root')!).render(
          <React.StrictMode>
            <App />
          </React.StrictMode>,
        )
        """
        try mainTsx.write(to: tempDir.appendingPathComponent("main.tsx"), atomically: true, encoding: .utf8)

        // Create tsconfig.json
        let tsconfig = """
        {
          "compilerOptions": {
            "target": "ES2020",
            "useDefineForClassFields": true,
            "lib": ["ES2020", "DOM", "DOM.Iterable"],
            "module": "ESNext",
            "skipLibCheck": true,
            "moduleResolution": "bundler",
            "allowImportingTsExtensions": true,
            "resolveJsonModule": true,
            "isolatedModules": true,
            "noEmit": true,
            "jsx": "react-jsx",
            "strict": true,
            "noUnusedLocals": true,
            "noUnusedParameters": true,
            "noFallthroughCasesInSwitch": true
          },
          "include": ["*.tsx"]
        }
        """
        try tsconfig.write(to: tempDir.appendingPathComponent("tsconfig.json"), atomically: true, encoding: .utf8)

        onMessage(BunMessage(text: "Project created at: \(tempDir.path)", type: .info))
    }

    private func handleOutput(_ output: String) {
        let lines = output.components(separatedBy: .newlines).filter { !$0.isEmpty }

        for line in lines {
            // Detect server ready
            if line.contains("Local:") && line.contains("localhost:") {
                if let portRange = line.range(of: #"localhost:(\d+)"#, options: .regularExpression),
                   let port = Int(line[portRange].replacingOccurrences(of: "localhost:", with: "")) {
                    onMessage(BunMessage(text: "Server ready at http://localhost:\(port)", type: .serverReady(port)))
                    continue
                }
            }

            // Detect errors
            if line.lowercased().contains("error") {
                onMessage(BunMessage(text: line, type: .error))
            } else {
                onMessage(BunMessage(text: line, type: .stdout))
            }
        }
    }
}

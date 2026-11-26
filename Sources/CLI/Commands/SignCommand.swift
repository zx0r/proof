import Darwin
import Foundation

// MARK: - Sign Command

/// Industrial-grade OpenSSH signing bridge for Git and CI/CD automation.
/// Directly implements the `gpg.ssh.program` interface required by Git's gpg-interface.c.
public enum SignCommand: Sendable {
    public enum SignError: Error, Sendable, CustomStringConvertible, Equatable {
        case agentSocketNotFound(path: String)
        case headlessSessionBlocked
        case invalidArguments(String)
        case executionFailed(errno: Int32, message: String)

        public var description: String {
            switch self {
            case let .agentSocketNotFound(path):
                "error: SecretAgent socket not found at '\(path)'. Is Secretive.app running?"
            case .headlessSessionBlocked:
                "error: hardware commit signing aborted — inbound headless SSH session detected (Touch ID unavailable)"
            case let .invalidArguments(msg):
                "error: \(msg)"
            case let .executionFailed(err, msg):
                "error: posix execution failed (\(err)): \(msg)"
            }
        }
    }

    /// Dispatches Git or OpenSSH signing invocation.
    /// Fast-path: intercepts `-Y` flags and forwards to `/usr/bin/ssh-keygen` with injected socket.
    public static func dispatch(_ args: [String]) throws(SignError) {
        // Handle help flag
        if CommandRouter.flag("-h", in: args) || CommandRouter.flag("--help", in: args) {
            printUsage()
            exit(ExitCode.ok.rawValue)
        }

        // 1. Guard against headless deadlock (Zero-Leakage Invariant)
        let env = ProcessInfo.processInfo.environment
        if env["SSH_CONNECTION"] != nil || env["SSH_CLIENT"] != nil {
            throw .headlessSessionBlocked
        }

        // 2. Resolve Secretive IPC socket
        let socketPath = StoreProvider.socketPath
        guard FileManager.default.fileExists(atPath: socketPath) else {
            throw .agentSocketNotFound(path: socketPath)
        }

        // 3. Determine effective argument vector for ssh-keygen
        var forwardArgs: [String] = []

        if args.first == "sign" {
            // Invoked via `secretive sign ...`
            forwardArgs = normalizeCLIArgs(Array(args.dropFirst()))
        } else if args.first == "-Y" || args.contains("-Y") {
            // Invoked directly by Git: `secretive -Y sign -n git -f ...`
            forwardArgs = args
        } else {
            forwardArgs = ["-Y", "sign"] + args
        }

        try executeOpenSSHKeygen(arguments: forwardArgs, socketPath: socketPath)
    }

    /// Replaces the current process image with `/usr/bin/ssh-keygen` via Darwin.execve
    /// with an explicitly constructed environment array containing SSH_AUTH_SOCK.
    nonisolated public static func executeOpenSSHKeygen(arguments: [String], socketPath: String) throws(SignError) {
        let executablePath = "/usr/bin/ssh-keygen"

        // Build argv: [executablePath, arg1, arg2, ..., NULL]
        let allArgs = [executablePath] + arguments
        var cArgs: [UnsafeMutablePointer<CChar>?] = allArgs.map { strdup($0) }
        cArgs.append(nil)

        // Build envp: preserve current environment, inject/override SSH_AUTH_SOCK
        var envDict = ProcessInfo.processInfo.environment
        envDict["SSH_AUTH_SOCK"] = socketPath

        let envStrings = envDict.map { "\($0.key)=\($0.value)" }
        var cEnv: [UnsafeMutablePointer<CChar>?] = envStrings.map { strdup($0) }
        cEnv.append(nil)

        // Defer memory cleanup in case execve fails and returns
        defer {
            for ptr in cArgs where ptr != nil {
                free(ptr)
            }
            for ptr in cEnv where ptr != nil {
                free(ptr)
            }
        }

        // Darwin.execve replaces the process image completely
        _ = Darwin.execve(executablePath, &cArgs, &cEnv)

        // If execve returns, an error occurred
        let err = errno
        throw .executionFailed(errno: err, message: String(cString: strerror(err)))
    }

    public static func normalizeCLIArgs(_ args: [String]) -> [String] {
        var result: [String] = ["-Y", "sign"]
        var i = 0
        while i < args.count {
            let arg = args[i]
            if arg == "--key" || arg == "-k" {
                if i + 1 < args.count {
                    result.append(contentsOf: ["-f", args[i + 1]])
                    i += 2
                    continue
                }
            } else if arg == "--namespace" || arg == "-n" {
                if i + 1 < args.count {
                    result.append(contentsOf: ["-n", args[i + 1]])
                    i += 2
                    continue
                }
            } else {
                result.append(arg)
            }
            i += 1
        }
        return result
    }

    private static func printUsage() {
        let text = """
        \(ANSI.bold)secretive sign\(ANSI.reset) — Hardware Git commit & artifact signing bridge

        \(ANSI.bold)USAGE\(ANSI.reset)
          secretive sign [options] <file>
          secretive -Y <subcommand> [args...]

        \(ANSI.bold)OPTIONS\(ANSI.reset)
          -n, --namespace <ns>    Signing namespace (default: git)
          -k, --key <path>        Path to public key identity (.pub)
          -h, --help              Show this help message

        \(ANSI.bold)GIT CONFIGURATION\(ANSI.reset)
          git config --global gpg.format ssh
          git config --global gpg.ssh.program secretive
        """
        print(text)
    }
}

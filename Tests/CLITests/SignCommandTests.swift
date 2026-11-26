import Foundation
import Testing
@testable import SecretiveCLI

// MARK: - SignCommand Tests

@Suite("SignCommand") @MainActor
struct SignCommandTests {
    // MARK: - Argument Normalization

    @Test("normalizeCLIArgs wraps with -Y sign")
    func normalizeBasic() {
        let normalized = SignCommand.normalizeCLIArgs(["file.txt"])
        #expect(normalized == ["-Y", "sign", "file.txt"])
    }

    @Test("normalizeCLIArgs converts --key to -f")
    func normalizeKeyOption() {
        let normalized = SignCommand.normalizeCLIArgs(["--key", "/path/to/key.pub", "commit_buffer"])
        #expect(normalized == ["-Y", "sign", "-f", "/path/to/key.pub", "commit_buffer"])
    }

    @Test("normalizeCLIArgs converts -k to -f")
    func normalizeShortKeyOption() {
        let normalized = SignCommand.normalizeCLIArgs(["-k", "/path/to/key.pub", "commit_buffer"])
        #expect(normalized == ["-Y", "sign", "-f", "/path/to/key.pub", "commit_buffer"])
    }

    @Test("normalizeCLIArgs converts --namespace to -n")
    func normalizeNamespace() {
        let normalized = SignCommand.normalizeCLIArgs(["--namespace", "git", "commit_buffer"])
        #expect(normalized == ["-Y", "sign", "-n", "git", "commit_buffer"])
    }

    @Test("normalizeCLIArgs converts -n to -n")
    func normalizeShortNamespace() {
        let normalized = SignCommand.normalizeCLIArgs(["-n", "git", "commit_buffer"])
        #expect(normalized == ["-Y", "sign", "-n", "git", "commit_buffer"])
    }

    // MARK: - Headless Protection

    @Test("dispatch fails fast when SSH_CONNECTION is set")
    func headlessSshConnectionFails() {
        setenv("SSH_CONNECTION", "10.0.0.1 50000 10.0.0.2 22", 1)
        defer { unsetenv("SSH_CONNECTION") }

        #expect(throws: SignCommand.SignError.headlessSessionBlocked) {
            try SignCommand.dispatch(["sign", "test"])
        }
    }

    @Test("dispatch fails fast when SSH_CLIENT is set")
    func headlessSshClientFails() {
        setenv("SSH_CLIENT", "10.0.0.1 50000 22", 1)
        defer { unsetenv("SSH_CLIENT") }

        #expect(throws: SignCommand.SignError.headlessSessionBlocked) {
            try SignCommand.dispatch(["sign", "test"])
        }
    }

    // MARK: - Error Descriptions

    @Test("SignError descriptions contain descriptive messages")
    func errorDescriptions() {
        let notFound = SignCommand.SignError.agentSocketNotFound(path: "/tmp/nonexistent.sock")
        #expect(notFound.description.contains("/tmp/nonexistent.sock"))
        #expect(notFound.description.contains("SecretAgent socket not found"))

        let headless = SignCommand.SignError.headlessSessionBlocked
        #expect(headless.description.contains("headless SSH session detected"))

        let invalid = SignCommand.SignError.invalidArguments("missing argument")
        #expect(invalid.description.contains("missing argument"))

        let execFailed = SignCommand.SignError.executionFailed(errno: 2, message: "No such file")
        #expect(execFailed.description.contains("posix execution failed"))
    }
}

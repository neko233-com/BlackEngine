import CryptoKit
import Foundation

@MainActor
final class WangPresentation {
    struct Grade {
        let enabled: Bool
        let words: [Int32]
        static let disabled = Grade(enabled: false, words: [0, 256, 256, 0, 256, 190, 0, 0])
    }

    struct Frame {
        let matrix: [Float]
        let fade: SIMD4<Float>
        let caption: String
        let finished: Bool
    }

    private final class VM {
        let engine: OpaquePointer

        init(_ bytes: Data) throws {
            guard (8...4_194_304).contains(bytes.count), bytes.starts(with: "WANGWBC1".utf8),
                  wang_embed_abi_version() == UInt32(WANG_EMBED_ABI_VERSION) else { throw Rejected.runtime("invalid archive or Embed ABI") }
            var config = WangConfig()
            config.allow_ffi = 0
            config.allow_native_pointer = 0
            config.single_thread = 1
            var pointer: OpaquePointer?
            guard wang_embed_init(&config, &pointer) == Self.ok, let pointer else { throw Rejected.runtime("Embed initialization") }
            let loaded = bytes.withUnsafeBytes {
                wang_embed_load_bytecode(pointer, $0.bindMemory(to: UInt8.self).baseAddress!, $0.count)
            }
            if loaded != Self.ok { wang_embed_shutdown(pointer); throw Rejected.runtime("archive load status \(loaded)") }
            engine = pointer
        }

        static let ok = Int32(WANG_OK.rawValue)
        deinit { wang_embed_shutdown(engine) }

        func invoke(_ name: String, _ values: [WangValue]) throws -> WangValue {
            var result = WangValue()
            let rc = name.withCString { function in
                values.withUnsafeBufferPointer {
                    wang_embed_call(engine, nil, 0, function, name.utf8.count, $0.baseAddress, $0.count, &result)
                }
            }
            guard rc == Self.ok else { throw Rejected.runtime("\(name) status \(rc)") }
            return result
        }

        func retainResult() throws -> Handle {
            let id = wang_embed_result_handle(engine)
            guard id != 0 else { throw Rejected.runtime("missing result handle") }
            return Handle(vm: self, id: id)
        }

        func values(of name: String, count: Int, args: [WangValue]) throws -> [WangValue] {
            _ = try invoke(name, args)
            let handle = try retainResult()
            var length = 0
            guard wang_embed_value_len(engine, handle.id, &length) == Self.ok, length == count else { throw Rejected.frame }
            return try (0..<length).map { index in
                var child = WangValue()
                guard wang_embed_value_get_index(engine, handle.id, index, &child) == Self.ok else { throw Rejected.frame }
                return child
            }
        }

        func text(of name: String, handle: Handle) throws -> String {
            let value = try invoke(name, [handle.argument])
            guard value.kind == Int32(WANG_KIND_STR.rawValue), value.s_len <= 4096 else { throw Rejected.frame }
            if value.s_len == 0 { return "" }
            guard let text = value.s,
                  let decoded = String(data: Data(bytes: text, count: value.s_len), encoding: .utf8)
            else { throw Rejected.frame }
            return decoded
        }
    }

    // Created and discarded on the draw actor and destroyed before its VM.
    private final class Handle {
        let vm: VM
        let id: UInt64
        init(vm: VM, id: UInt64) { self.vm = vm; self.id = id }
        deinit { _ = wang_embed_value_release(vm.engine, id) }
        var argument: WangValue {
            var value = WangValue()
            value.kind = Int32(WANG_KIND_HANDLE.rawValue)
            value.u = id
            return value
        }
    }

    enum Rejected: Error { case runtime(String), bounds, frame, asset(String) }
    private let vm: VM
    private let language: String
    private var active: Handle
    private(set) var revision: Int32 = 0
    private(set) var frame: Frame?
    private(set) var grade: Grade?

    init(archive: Data, sha256: String, language: String) throws {
        guard SHA256.hash(data: archive).map({ String(format: "%02x", $0) }).joined() == sha256 else {
            throw Rejected.runtime("archive digest mismatch")
        }
        let vm = try VM(archive)
        _ = try vm.invoke("presentation_create", [])
        active = try vm.retainResult()
        self.vm = vm
        self.language = language
    }

    static func preferredLanguage() -> String {
        let tag = Locale.preferredLanguages.first ?? "en"
        if tag.hasPrefix("zh-Hant") || tag.hasPrefix("zh-TW") || tag.hasPrefix("zh-HK") || tag.hasPrefix("zh-MO") { return "zh-TW" }
        return tag.hasPrefix("zh") ? "zh-CN" : "en"
    }

    func prepare(_ snapshot: PresentationFeed.Snapshot, revision: Int32) throws -> PresentationFeed.Install {
        guard revision > self.revision, (1...PresentationFeed.trackLimit).contains(snapshot.timeline.count),
              (1...PresentationFeed.trackLimit).contains(snapshot.director.count),
              (1...PresentationFeed.postLimit).contains(snapshot.post.count) else { throw Rejected.bounds }
        let candidate = try snapshot.timeline.withUnsafeBytes { timeline in
            try snapshot.director.withUnsafeBytes { director in
                try snapshot.post.withUnsafeBytes { post in
                    _ = try vm.invoke("presentation_prepare", [active.argument, Self.string(timeline), Self.string(director), Self.string(post)])
                    return try vm.retainResult()
                }
            }
        }
        let error = try vm.text(of: "presentation_error", handle: candidate)
        if !error.isEmpty { throw Rejected.asset(error) }
        let values = try vm.values(of: "presentation_grade", count: 9, args: [candidate.argument])
        let ints = values.compactMap { $0.kind == Int32(WANG_KIND_INT.rawValue) ? Int32(exactly: $0.i) : nil }
        guard ints.count == 9, (0...1).contains(ints[0]) else { throw Rejected.frame }
        let nextGrade = Grade(enabled: ints[0] == 1, words: Array(ints[1...]))
        let first = try sample(candidate, ticks: 0, signals: 0, score: 0)
        // Store calls this on the same actor, after its durable rename. All
        // fallible work has finished and the old handle can be released now.
        return { [self, candidate, nextGrade, first] in
            active = candidate
            frame = first
            grade = nextGrade
            self.revision = revision
        }
    }

    func advance(ticks: Int32, signals: Int32, score: Int64) throws {
        guard revision > 0, ticks > 0, frame?.finished != true else { return }
        frame = try sample(active, ticks: ticks, signals: signals, score: score)
    }

    private func sample(_ handle: Handle, ticks: Int32, signals: Int32, score: Int64) throws -> Frame {
        let values = try Data(language.utf8).withUnsafeBytes { locale in
            try vm.values(of: "presentation_frame", count: 19, args: [handle.argument, Self.integer(Int64(ticks)),
                            Self.integer(Int64(signals)), Self.integer(score), Self.string(locale)])
        }
        let numbers = values.compactMap { $0.kind == Int32(WANG_KIND_FLOAT.rawValue) && $0.f.isFinite ? Float($0.f) : nil }
        guard numbers.count == 19, numbers.allSatisfy(\.isFinite), (numbers[0] == 0 || numbers[0] == 1),
              (0...16_777_215).contains(numbers[1]), (0...256).contains(numbers[2]) else { throw Rejected.frame }
        let rgb = UInt32(numbers[1])
        let fade = SIMD4<Float>(Float(rgb >> 16), Float(rgb >> 8 & 255), Float(rgb & 255), numbers[2])
            / SIMD4<Float>(255, 255, 255, 256)
        return Frame(matrix: Array(numbers[3...]), fade: fade, caption: try vm.text(of: "presentation_caption", handle: handle),
                     finished: numbers[0] == 1)
    }

    private static func integer(_ number: Int64) -> WangValue {
        var value = WangValue(); value.kind = Int32(WANG_KIND_INT.rawValue); value.i = number
        return value
    }

    private static func string(_ bytes: UnsafeRawBufferPointer) -> WangValue {
        var value = WangValue(); value.kind = Int32(WANG_KIND_STR.rawValue)
        value.s = bytes.bindMemory(to: CChar.self).baseAddress; value.s_len = bytes.count
        return value
    }
}

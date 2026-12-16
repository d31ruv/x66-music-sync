import AudioToolbox
import CoreAudio
import Foundation

enum AudioError: Error, CustomStringConvertible {
    case call(String, OSStatus)

    var description: String {
        switch self {
        case .call(let what, let status): return "\(what) failed (OSStatus \(status))"
        }
    }
}

private func check(_ what: String, _ status: OSStatus) throws {
    guard status == noErr else { throw AudioError.call(what, status) }
}

private func readProperty<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) throws -> T {
    var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    try check("Read audio property", AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value))
    return value
}

private func deviceUID(_ device: AudioObjectID) throws -> String {
    var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var uid: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    try check("Read output device UID", AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid))
    guard let uid else { throw AudioError.call("Read output device UID", -1) }
    return uid.takeRetainedValue() as String
}

final class SystemAudio {
    let sampleRate: Double
    private let ring: SampleRing
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?

    init(ring: SampleRing) throws {
        self.ring = ring
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.muteBehavior = .unmuted
        description.isPrivate = true
        try check("Create system audio tap", AudioHardwareCreateProcessTap(description, &tapID))

        let format = try readProperty(tapID, kAudioTapPropertyFormat, AudioStreamBasicDescription())
        sampleRate = format.mSampleRate

        let output = try readProperty(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultSystemOutputDevice, AudioObjectID(kAudioObjectUnknown))
        let outputUID = try deviceUID(output)

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "x66sync system audio",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        try check("Create aggregate device", AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID))

        let ring = self.ring
        try check("Create audio IO proc", AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, nil) { _, input, _, _, _ in
            ring.append(UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)))
        })
        try check("Start audio capture", AudioDeviceStart(aggregateID, procID))
    }

    deinit {
        if let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        AudioHardwareDestroyAggregateDevice(aggregateID)
        AudioHardwareDestroyProcessTap(tapID)
    }
}

final class SampleRing {
    private var samples: [Float]
    private var writeIndex = 0
    private let lock = NSLock()

    init(capacity: Int) {
        samples = [Float](repeating: 0, count: capacity)
    }

    func append(_ buffers: UnsafeMutableAudioBufferListPointer) {
        guard let first = buffers.first else { return }
        let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / max(Int(first.mNumberChannels), 1)
        let totalChannels = buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
        guard frames > 0, totalChannels > 0 else { return }

        lock.lock()
        defer { lock.unlock() }
        for frame in 0..<frames {
            var sum: Float = 0
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let channels = Int(buffer.mNumberChannels)
                for channel in 0..<channels { sum += data[frame * channels + channel] }
            }
            samples[writeIndex] = sum / Float(totalChannels)
            writeIndex = (writeIndex + 1) % samples.count
        }
    }

    func latest(_ count: Int) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return (0..<count).map { samples[(writeIndex - count + $0 + samples.count) % samples.count] }
    }
}

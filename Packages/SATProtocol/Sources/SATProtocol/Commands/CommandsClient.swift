/// Actions of the device.
public struct CommandsClient: Sendable {
	let client: SATClient

	/// The groups that have commands available to this client.
	public func listGroups() async throws -> [SATGroup] {
		try await client.listGroups(.commands)
	}

	/// The commands of a group in ascending order. An unknown group is an empty one.
	public func listIDs(_ group: SATGroup) async throws -> [UInt8] {
		try await client.listIDs(.commands, group)
	}

	public func describe(_ address: ObjectAddress) async throws -> CommandInfo {
		try await client.get(.commands, .describe, address, decode: CommandInfo.init(from:))
	}

	/// The metadata of all commands of a group.
	public func describeGroup(_ group: SATGroup) async throws -> [ObjectDescription<CommandInfo>] {
		try await client.readPages(.commands, .describeGroup, group) { ObjectDescription(address: $0, info: try CommandInfo(from: &$1)) }
	}

	/// Calls a command once and waits until it ends.
	///
	/// A command that was called returns ``CommandResult/ok(_:)`` or ``CommandResult/failed(_:)``.
	/// An error means that it was not called, unless ``SATError/isOutcomeUnknown`` is `true`.
	///
	/// - Parameter timeout: In seconds, instead of the timeout of the client.
	public func invoke<Request, Response>(
		_ command: Command<Request, Response>, _ request: Request, timeout: Double? = nil
	) async throws -> CommandResult<Response> {
		let message = try SATProtocol.Request(subsystem: .commands, operation: .invoke) { writer in
			try writer.write(command.address)
			try writer.write(request)
		}
		let response = try await client.exchange(message, timeout: timeout)
		let isFailed = response.code == .access(.failed)
		if !isFailed { try response.check() }

		return try decoding {
			var reader = response.body
			let value = try reader.read(Response.self)
			try reader.finish()
			return isFailed ? .failed(value) : .ok(value)
		}
	}

	/// Calls a command without a request.
	public func invoke<Response>(_ command: Command<NoData, Response>, timeout: Double? = nil) async throws -> CommandResult<Response> {
		try await invoke(command, NoData(), timeout: timeout)
	}
}

extension SATClient {
	public nonisolated var commands: CommandsClient { CommandsClient(client: self) }
}

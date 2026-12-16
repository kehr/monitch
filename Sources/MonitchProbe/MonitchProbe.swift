import Foundation
import MonitchCore
import MonitchDDC

@main
struct MonitchProbe {
    static func main() async {
        let backend = NativeDisplayBackend()
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.isEmpty || arguments == ["list"] || (arguments.count == 3 && arguments[0] == "set")
        else {
            print("Usage: MonitchProbe list | set <display-id> <input-code>")
            exit(2)
        }
        let displays = await backend.scan()
        if arguments.first == "set" {
            guard let code = InputCode.parse(arguments[2]) else {
                print("The input code must be 1...255 or hexadecimal using 0x.")
                exit(2)
            }
            do {
                try await backend.selectInput(displayID: arguments[1], code: code)
                print("Switch request sent; verify the actual picture and the later read-back state.")
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            do {
                let data = try encoder.encode(displays)
                print(String(decoding: data, as: UTF8.self))
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
        }
    }
}

import Foundation

let service = SiftHelperService()
let listener = NSXPCListener(machServiceName: SiftHelperService.machServiceName)
listener.delegate = service
listener.resume()

RunLoop.current.run()

import Foundation

let service = ReclaimHelperService()
let listener = NSXPCListener(machServiceName: ReclaimHelperService.machServiceName)
listener.delegate = service
listener.resume()

RunLoop.current.run()

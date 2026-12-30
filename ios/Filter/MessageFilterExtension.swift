import IdentityLookup

final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling {
    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        // כשאין מודל או טקסט, ההודעה עוברת כרגיל
        let isSpam = queryRequest.messageBody.map { Classifier.bundled?.isSpam($0) ?? false } ?? false
        response.action = isSpam ? .junk : .allow
        completion(response)
    }
}

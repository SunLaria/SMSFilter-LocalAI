import IdentityLookup

final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling {
    /// ספאם הולך לזבל. כל השאר, וגם כשאין מודל או טקסט, עובר כרגיל
    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        let isSpam = queryRequest.messageBody.map { ModelStore.load()?.isSpam($0) ?? false } ?? false
        response.action = isSpam ? .junk : .allow
        completion(response)
    }
}

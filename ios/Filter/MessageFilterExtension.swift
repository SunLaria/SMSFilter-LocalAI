import IdentityLookup

final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling {
    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        // ניסוי: מילה קבועה. בהמשך כאן יופעל המודל
        let isTest = queryRequest.messageBody?.contains("בדיקה") ?? false
        response.action = isTest ? .junk : .allow
        completion(response)
    }
}

import IdentityLookup

final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling, ILMessageFilterCapabilitiesQueryHandling {
    /// התיקיות שמופיעות באפליקציית ההודעות
    func handle(_ capabilitiesQueryRequest: ILMessageFilterCapabilitiesQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterCapabilitiesQueryResponse) -> Void) {
        let response = ILMessageFilterCapabilitiesQueryResponse()
        response.transactionalSubActions = [.transactionalFinance, .transactionalOrders, .transactionalReminders,
                                            .transactionalHealth, .transactionalPublicServices]
        response.promotionalSubActions = [.promotionalOffers, .promotionalCoupons, .promotionalOthers]
        completion(response)
    }

    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        // כשאין מודל או טקסט, ההודעה עוברת כרגיל
        var folder = Folder.inbox
        if let text = queryRequest.messageBody, let classifier = ModelStore.load() {
            folder = Folder.decide(text, isSpam: classifier.isSpam(text), settings: ModelStore.settings())
        }
        (response.action, response.subAction) = folder.response
        completion(response)
    }
}

private extension Folder {
    var response: (ILMessageFilterAction, ILMessageFilterSubAction) {
        switch self {
        case .inbox: return (.allow, .none)
        case .junk: return (.junk, .none)
        case .offers: return (.promotion, .promotionalOffers)
        case .coupons: return (.promotion, .promotionalCoupons)
        case .promotions: return (.promotion, .promotionalOthers)
        case .finance: return (.transaction, .transactionalFinance)
        case .orders: return (.transaction, .transactionalOrders)
        case .reminders: return (.transaction, .transactionalReminders)
        case .health: return (.transaction, .transactionalHealth)
        case .government: return (.transaction, .transactionalPublicServices)
        }
    }
}

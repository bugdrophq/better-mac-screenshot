import SwiftUI

extension Shot {
    enum Page: String, CaseIterable, Sendable {
        case checkout = "Checkout"
        case payment = "Payment"
        case receipt = "Receipt"
    }

    static let fullSize = CGSize(width: 524, height: 330)
    static var examples: [Shot] {
        let pay = Pin(position: CGPoint(x: 365, y: 284), note: "Does Continue charge my card?")
        let total = Pin(position: CGPoint(x: 385, y: 229), note: "Show the billing frequency.")
        let error = Pin(position: CGPoint(x: 345, y: 162), note: "Move the error below the expiration field.")
        let clipped = Pin(position: CGPoint(x: 397, y: 198), note: "The receipt number is clipped.")
        let checkout = Shot(page: .checkout, pins: [pay, total])
        let payment = Shot(page: .payment, pins: [error])
        let receipt = Shot(page: .receipt, pins: [clipped])
        return [checkout, payment, receipt]
    }
}

import Foundation

public struct SampleNotificationTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let sourceAppName: String
    public let title: String
    public let body: String

    public static let defaults: [SampleNotificationTemplate] = [
        SampleNotificationTemplate(
            id: "sample.delivery",
            label: "Food Delivery Update",
            sourceAppName: "Uber Eats",
            title: "Courier is 6 minutes away",
            body: "Your order #ORD-4821 from Bistro Verde ($28.50) has been picked up by Alex and is arriving today."
        ),
        SampleNotificationTemplate(
            id: "sample.payment",
            label: "Payment Confirmation",
            sourceAppName: "Revolut",
            title: "Card payment of €42.90",
            body: "You paid €42.90 at Nordstrom Online. Receipt available at https://example.com/receipts/8841."
        ),
        SampleNotificationTemplate(
            id: "sample.meeting",
            label: "Meeting Invitation",
            sourceAppName: "Slack",
            title: "Architecture Sync Tomorrow at 2:00 PM",
            body: "Maya invited you to Architecture Sync tomorrow at 2:00 PM with the platform team."
        ),
        SampleNotificationTemplate(
            id: "sample.flight",
            label: "Flight Update",
            sourceAppName: "Flighty",
            title: "Gate assigned for BA402",
            body: "Flight BA402 to London Heathrow is on schedule. Boarding starts at Gate B14 tomorrow at 9:15 AM."
        ),
        SampleNotificationTemplate(
            id: "sample.message",
            label: "Incoming Message",
            sourceAppName: "WhatsApp",
            title: "New message from Daniel",
            body: "Hey, can you confirm if Thursday at 4:00 PM works for the design review?"
        ),
        SampleNotificationTemplate(
            id: "sample.shopping",
            label: "Shopping Order Update",
            sourceAppName: "Amazon Shopping",
            title: "Package PKG-9042 shipped",
            body: "Your shipment PKG-9042 ($119.00) left the fulfillment center. Track at https://example.com/track/PKG-9042."
        ),
        SampleNotificationTemplate(
            id: "sample.subscription",
            label: "Subscription Renewal",
            sourceAppName: "Spotify",
            title: "Subscription renews in 3 days",
            body: "Your Spotify Duo membership ($14.99 USD) auto-renews next Monday. Review billing in account settings."
        )
    ]
}

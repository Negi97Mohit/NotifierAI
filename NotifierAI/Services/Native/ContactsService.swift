import Foundation
import Observation
import Contacts

public struct ContactSummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let fullName: String
    public let organization: String?
    public let phoneNumbers: [String]
    public let emails: [String]
}

/// On-demand Contacts lookup using Apple's Contacts framework (`CNContactStore`).
@MainActor
@Observable
public final class ContactsService {
    public private(set) var searchResults: [ContactSummary] = []

    private let permissionManager: PermissionManager
    private var contactStore: CNContactStore { permissionManager.contactStore }

    public init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
    }

    public func ensureAuthorized() async throws {
        permissionManager.refreshAllStatuses()
        if permissionManager.contactsState == .authorized { return }
        if permissionManager.contactsState == .notDetermined {
            let granted = try await permissionManager.requestContactsAccess()
            if !granted {
                throw NSError(domain: "NotifierAI.Contacts", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Contacts permission was not granted."
                ])
            }
            return
        }
        throw NSError(domain: "NotifierAI.Contacts", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Contacts access is \(permissionManager.contactsState.rawValue). Enable access in iOS Settings."
        ])
    }

    @discardableResult
    public func searchContacts(query: String) async throws -> [ContactSummary] {
        try await ensureAuthorized()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let keys: [CNKeyDescriptor] = [
            CNContactIdentifierKey as CNKeyDescriptor,
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor
        ]

        let fetched: [CNContact]
        if trimmed.isEmpty {
            let request = CNContactFetchRequest(keysToFetch: keys)
            var list: [CNContact] = []
            try contactStore.enumerateContacts(with: request) { contact, stop in
                list.append(contact)
                if list.count >= 25 { stop.pointee = true }
            }
            fetched = list
        } else {
            let predicate = CNContact.predicateForContacts(matchingName: trimmed)
            fetched = try contactStore.unifiedContacts(matching: predicate, keysToFetch: keys)
        }

        let mapped = fetched.map { contact in
            let full = [contact.givenName, contact.familyName]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return ContactSummary(
                id: contact.identifier,
                fullName: full.isEmpty ? (contact.organizationName.isEmpty ? "Unnamed Contact" : contact.organizationName) : full,
                organization: contact.organizationName.isEmpty ? nil : contact.organizationName,
                phoneNumbers: contact.phoneNumbers.map { $0.value.stringValue },
                emails: contact.emailAddresses.map { String($0.value) }
            )
        }

        self.searchResults = mapped
        return mapped
    }
}

import SwiftUI

/// Guided, transparent first-launch onboarding explaining how NotifierAI works
/// and requesting selected iOS permissions upfront to avoid mid-task interruptions.
public struct OnboardingView: View {
    @Bindable var container: AppContainer
    public var isReplay: Bool = false
    public var onFinish: (() -> Void)? = nil

    @State private var currentPage = 0
    @State private var enableCalendar = true
    @State private var enableReminders = true
    @State private var enableContacts = true
    @State private var enableNotifications = true
    @State private var isRequestingPermissions = false

    public init(container: AppContainer, isReplay: Bool = false, onFinish: (() -> Void)? = nil) {
        self.container = container
        self.isReplay = isReplay
        self.onFinish = onFinish
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $currentPage) {
                    welcomePage.tag(0)
                    discoveryPage.tag(1)
                    permissionsPage.tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                bottomBar
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            }
            .background(NotifierTheme.Colors.groupedBackground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if currentPage < 2 {
                        Button("Skip") {
                            finishOnboarding()
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
            }
            .onAppear {
                container.permissionManager.refreshAllStatuses()
            }
        }
    }

    // MARK: - Pages

    private var welcomePage: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 18)

                AppSymbolBadge(systemImage: "bell.badge.waveform.fill", tint: .accentColor, size: 78)

                VStack(spacing: 8) {
                    Text("Welcome to NotifierAI")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("Turn alerts, messages, and connected services into clear actions and multi-step tasks.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }

                VStack(spacing: 12) {
                    featureCard(
                        icon: "square.grid.2x2.fill",
                        tint: .indigo,
                        title: "Discover & Connect Apps",
                        detail: "Scan supported iPhone apps, search the App Store directory, and link MCP servers, REST APIs, or Shortcuts."
                    )
                    featureCard(
                        icon: "text.magnifyingglass",
                        tint: .blue,
                        title: "Analyze On-Device",
                        detail: "Extract dates, amounts, tracking codes, and contacts privately on your iPhone with no API key required."
                    )
                    featureCard(
                        icon: "arrow.triangle.branch",
                        tint: .green,
                        title: "Run Multi-Step Workflows",
                        detail: "Chain lookups, calendar checks, reminders, and external tools together with your approval."
                    )
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 24)
        }
    }

    private var discoveryPage: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 18)

                AppSymbolBadge(systemImage: "iphone.radiowaves.left.and.right", tint: .blue, size: 78)

                VStack(spacing: 8) {
                    Text("How App Discovery Works")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("iOS protects your privacy by limiting which installed apps another app can inspect.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }

                VStack(spacing: 12) {
                    featureCard(
                        icon: "checkmark.seal.fill",
                        tint: .green,
                        title: "\(container.discoveryService.detectedSchemeCount) Apps Already Detected",
                        detail: "NotifierAI probes Apple's maximum 50 permitted URL schemes automatically to recognize installed apps."
                    )
                    featureCard(
                        icon: "magnifyingglass.circle.fill",
                        tint: .orange,
                        title: "App Store Lookup & Custom Links",
                        detail: "For any other app, look it up in the App Store right inside the Apps tab, verify its URL scheme, or attach an API or Shortcut."
                    )
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 24)
        }
    }

    private var permissionsPage: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 12)

                VStack(spacing: 8) {
                    Text("Authorize Apple Services")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("Choose which native frameworks NotifierAI can access now so workflows run smoothly without repeated popups.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }

                VStack(spacing: 10) {
                    onboardingPermissionRow(
                        icon: "calendar",
                        tint: .red,
                        title: "Calendar",
                        detail: "Check scheduling conflicts and create events.",
                        state: container.permissionManager.calendarState,
                        isOn: $enableCalendar
                    )
                    onboardingPermissionRow(
                        icon: "checklist",
                        tint: .blue,
                        title: "Reminders",
                        detail: "Create and complete follow-up tasks.",
                        state: container.permissionManager.remindersState,
                        isOn: $enableReminders
                    )
                    onboardingPermissionRow(
                        icon: "person.crop.circle",
                        tint: .indigo,
                        title: "Contacts",
                        detail: "Look up people when scheduling or replying.",
                        state: container.permissionManager.contactsState,
                        isOn: $enableContacts
                    )
                    onboardingPermissionRow(
                        icon: "bell.badge",
                        tint: .orange,
                        title: "Notifications",
                        detail: "Deliver local reminder and action alerts.",
                        state: container.permissionManager.notificationsState,
                        isOn: $enableNotifications
                    )
                }
                .padding(.horizontal, 20)

                Text("You can change any permission later in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Bottom Action Bar

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if currentPage < 2 {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        currentPage += 1
                    }
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
            } else {
                let hasPendingSelections =
                    (enableCalendar && container.permissionManager.calendarState == .notDetermined) ||
                    (enableReminders && container.permissionManager.remindersState == .notDetermined) ||
                    (enableContacts && container.permissionManager.contactsState == .notDetermined) ||
                    (enableNotifications && container.permissionManager.notificationsState == .notDetermined)

                Button {
                    Task { await grantAndContinue() }
                } label: {
                    HStack {
                        if isRequestingPermissions {
                            ProgressView()
                                .tint(.white)
                                .padding(.trailing, 4)
                        }
                        Text(hasPendingSelections ? "Allow Selected & Start" : "Get Started")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRequestingPermissions)

                if hasPendingSelections {
                    Button("Not Now") {
                        finishOnboarding()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .disabled(isRequestingPermissions)
                }
            }
        }
    }

    // MARK: - Helpers

    private func featureCard(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AppSymbolBadge(systemImage: icon, tint: tint, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotifierTheme.Colors.surface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.md, style: .continuous))
    }

    private func onboardingPermissionRow(
        icon: String,
        tint: Color,
        title: String,
        detail: String,
        state: SystemPermissionState,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 12) {
            AppSymbolBadge(systemImage: icon, tint: tint, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if state == .notDetermined {
                Toggle("", isOn: isOn)
                    .labelsHidden()
            } else {
                StatusPill(
                    title: state == .authorized ? "Granted" : state.rawValue,
                    color: state == .authorized ? .green : .orange
                )
            }
        }
        .padding(12)
        .background(NotifierTheme.Colors.surface, in: RoundedRectangle(cornerRadius: NotifierTheme.Radius.md, style: .continuous))
    }

    private func grantAndContinue() async {
        isRequestingPermissions = true
        await container.permissionManager.requestPermissionsUpfront(
            calendar: enableCalendar,
            reminders: enableReminders,
            contacts: enableContacts,
            notifications: enableNotifications
        )
        isRequestingPermissions = false
        finishOnboarding()
    }

    private func finishOnboarding() {
        container.discoveryService.reloadCatalog()
        container.integrationRegistry.rebuildRegistry()
        container.permissionManager.completeOnboarding()
        onFinish?()
    }
}

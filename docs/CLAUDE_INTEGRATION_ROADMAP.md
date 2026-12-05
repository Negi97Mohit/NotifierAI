# Claude Integration Roadmap (Phase 2)

NotifierAI Phase 1 operates entirely via `LocalRuleBasedProvider` (`AIProvider`) and deterministic `ActionEngine` routing. No Anthropic API calls are executed in Phase 1.

## Existing Phase 2 Seams Already Built

1. **`AIProvider` Protocol (`NotifierAI/Services/AI/AIProvider.swift`)**
   - `NotificationIntelligenceEngine` depends solely on `AIProvider`.
   - `ClaudeProvider` already conforms to `AIProvider` and checks Keychain for `claude.anthropic.api_key`.
2. **Secure Credential Management (`NotifierAI/Services/AI/ClaudeConfigService.swift`)**
   - Users can store/remove an Anthropic API key in the iOS Keychain and choose a preferred model (`claude-sonnet-4-6`, `claude-opus-4-6`, `claude-haiku-4-5`) in **Settings → Claude Configuration**.
3. **Unified `IntegrationRegistry` & `MCPClientService`**
   - Connected MCP tools already carry full JSON `inputSchema`, `description`, and `annotations` (`readOnlyHint`, `destructiveHint`)—the exact metadata Claude's tool-use API consumes.

## Planned Phase 2 Implementation Steps

1. Implement `AnthropicMessagesClient` inside `ClaudeProvider` calling `POST https://api.anthropic.com/v1/messages` with the Keychain-stored `x-api-key` and `anthropic-version` header.
2. Map enabled `MCPToolDefinition` entries and verified native `AppCapability` descriptors into Claude `tools` definitions.
3. Use `ClaudeProvider.analyzeNotification(_:context:)` to produce `NotificationAnalysis` (natural-language summary, intent, entity normalization, and multi-step `ActionSuggestion` sequences).
4. Route every Claude-proposed tool call back through `ActionEngine.execute(_:)` so permission checks, user confirmation prompts for sensitive actions, and SwiftData activity logging remain strictly enforced.

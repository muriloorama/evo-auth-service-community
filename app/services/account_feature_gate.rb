# frozen_string_literal: true

# AccountFeatureGate is the single source of truth for "what is this
# workspace allowed to do?". It merges per-account overrides (stored in
# `accounts.features` and `accounts.settings`) on top of the platform-wide
# defaults defined in `config/account_defaults.yml`.
#
# Design rules:
#   1. Defaults = TUDO LIBERADO. An empty `features={}` / `settings={}`
#      hash must behave exactly like a brand-new workspace with no
#      restrictions — never block existing tenants.
#   2. `nil` limits mean "unlimited". `under_limit?` short-circuits to true
#      when the resolved limit is nil.
#   3. Keys are dotted paths (e.g. `"channels.whatsapp_cloud"`,
#      `"features.pipelines"`, `"ai.enabled"`). The root prefixes are
#      `features` (boolean toggles) and `limits` (integers); the gate
#      accepts both bare keys (`"pipelines"` → `features.pipelines`) and
#      explicit ones for clarity at call sites.
#
# This module is intentionally pure-Ruby with no Rails/Account coupling
# beyond reading `account.features` / `account.settings`. The CRM service
# mirrors it via `lib/account_feature_gate.rb` so both processes share
# behaviour. We keep it as a top-level constant (NOT nested under the
# `Account` model) so Zeitwerk doesn't conflate the model class with this
# service module.
module AccountFeatureGate
  DEFAULTS_PATH = Rails.root.join('config', 'account_defaults.yml').freeze

  class << self
    # Returns the merged hash {limits:, ai:, channels:, features:} for a
    # given account. Used by the super-admin endpoint so the UI can
    # pre-populate every toggle even when the account has never been
    # touched.
    def snapshot(account)
      deep_merge_indifferent(defaults, overrides(account))
    end

    # `key` accepts: "channels.whatsapp_cloud", "features.pipelines",
    # "ai.enabled", or shorthand like "pipelines" (assumed under
    # `features.`) and "whatsapp_cloud" (assumed under `channels.`).
    def allows?(account, key)
      path = normalize_path(key)
      value = dig_with_fallback(account, path)
      # Absence of an explicit override == permitted by default.
      return true if value.nil?
      !!value
    end

    # `key` accepts "max_inboxes" (assumed under `limits.`),
    # "limits.max_inboxes", or "ai.max_bots".
    # Returns Integer or nil. nil = unlimited.
    def limit(account, key)
      path = normalize_limit_path(key)
      value = dig_settings(account, path)
      return value if value.is_a?(Integer)
      return nil if value.nil? || value == ''

      # Tolerate strings coming from the JSON column.
      Integer(value, exception: false)
    end

    def under_limit?(account, key, current_count)
      cap = limit(account, key)
      cap.nil? || current_count < cap
    end

    def defaults
      @defaults ||= load_defaults
    end

    # Test hook — clears the memoized YAML so specs and console reloads
    # pick up edits without restarting the process.
    def reset_defaults!
      @defaults = nil
    end

    private

    def load_defaults
      return {} unless File.exist?(DEFAULTS_PATH)

      raw = YAML.safe_load_file(DEFAULTS_PATH, permitted_classes: [Symbol]) || {}
      raw.deep_stringify_keys
    end

    def overrides(account)
      feats = account_value(account, :features) || {}
      sets  = account_value(account, :settings) || {}

      merged = {}
      merged['features']  = feats['features'] if feats['features'].is_a?(Hash)
      merged['ai']        = feats['ai']       if feats['ai'].is_a?(Hash)
      merged['channels']  = feats['channels'] if feats['channels'].is_a?(Hash)

      # `settings.limits` keeps numeric caps separate from feature flags.
      merged['limits']    = sets['limits']    if sets['limits'].is_a?(Hash)
      merged
    end

    def account_value(account, key)
      if account.respond_to?(key)
        account.public_send(key)
      elsif account.is_a?(Hash)
        account[key.to_s] || account[key]
      end
    end

    def dig_with_fallback(account, path)
      ovr = overrides(account).dig(*path)
      return ovr unless ovr.nil?
      defaults.dig(*path)
    end

    def dig_settings(account, path)
      sets = account_value(account, :settings) || {}
      # Allow either nested ({limits: {max_inboxes: 5}}) or flat string keys.
      sets = sets.deep_stringify_keys if sets.respond_to?(:deep_stringify_keys)
      ovr = sets.dig(*path)
      return ovr unless ovr.nil?
      defaults.dig(*path)
    end

    # Normalizes a feature/channel/ai key into its full path inside the
    # snapshot hash. Bare keys default to `features.<key>`.
    def normalize_path(key)
      parts = key.to_s.split('.')
      return parts if parts.length >= 2

      bare = parts[0]
      case bare
      when 'enabled' then ['ai', 'enabled']
      when 'whatsapp_cloud', 'whatsapp_uazapi', 'whatsapp_evolution',
           'instagram', 'facebook', 'email', 'webhook', 'api'
        ['channels', bare]
      else
        ['features', bare]
      end
    end

    def normalize_limit_path(key)
      parts = key.to_s.split('.')
      return parts if parts.length >= 2

      bare = parts[0]
      # `ai.max_bots` lives in features (it's a soft cap on bots), but
      # historically callers might pass `max_bots`.
      return ['ai', 'max_bots'] if bare == 'max_bots'
      ['limits', bare]
    end

    def deep_merge_indifferent(a, b)
      merger = proc do |_k, v1, v2|
        if v1.is_a?(Hash) && v2.is_a?(Hash)
          v1.merge(v2, &merger)
        else
          v2.nil? ? v1 : v2
        end
      end
      a.deep_stringify_keys.merge(b.deep_stringify_keys, &merger)
    end
  end
end

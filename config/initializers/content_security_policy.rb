# frozen_string_literal: true

# What the browser may load and run on our pages. If someone manages to inject a
# script, this is what stops it from running.
#
# Report-only for now: nothing is blocked, and problems are posted to
# /csp_reports. The test environment enforces it, so the system tests fail if a
# page breaks. To enforce it everywhere, remove the report_only line below once
# the reports are quiet.
#
# There is no nonce: put JavaScript in a Stimulus controller, not in a page.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src     :self
    policy.script_src      :self, "https://challenges.cloudflare.com", "https://unpkg.com"
    # Inline styles are used across the pages and by Leaflet
    policy.style_src       :self, :unsafe_inline, "https://fonts.googleapis.com", "https://cdnjs.cloudflare.com", "https://unpkg.com"
    policy.font_src        :self, :data, "https://fonts.gstatic.com", "https://cdnjs.cloudflare.com"
    # Any https image: map tiles, GitHub photos, uploads, thumbnails
    policy.img_src         :self, :data, :blob, :https
    # Speaker photos are uploaded straight to DigitalOcean Spaces
    policy.connect_src     :self, "https://challenges.cloudflare.com", "https://*.digitaloceanspaces.com"
    policy.frame_src       "https://challenges.cloudflare.com"
    policy.form_action     :self, "https://github.com" # GitHub sign-in redirects there
    policy.frame_ancestors :self
    policy.base_uri        :self
    policy.object_src      :none
    policy.report_uri      "/csp_reports"
  end

  config.content_security_policy_report_only = !Rails.env.test?
end

# Motor Admin (/admin) is a separate app with its own needs. Checked on each
# request, so its controllers (and our helpers, which use the database) aren't
# loaded while the app starts.
ActiveSupport.on_load(:action_controller_base) do
  content_security_policy(false, if: -> { is_a?(Motor::ApplicationController) })
end

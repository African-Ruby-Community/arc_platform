# frozen_string_literal: true

module TwoFactorHelper
  # An inline SVG: the secret in it is never sent to another site
  def two_factor_qr_code(credential)
    svg = RQRCode::QRCode.new(credential.provisioning_uri).as_svg(module_size: 5, use_path: true, viewbox: true)
    svg.html_safe # rubocop:disable Rails/OutputSafety -- made by the library, from modules only
  end
end

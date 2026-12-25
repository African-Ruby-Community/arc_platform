# frozen_string_literal: true

# Browsers post here what the content security policy blocked, or would have
# blocked: see config/initializers/content_security_policy.rb. Only the rule and
# the blocked host are logged: page addresses can contain private links.
class CspReportsController < ActionController::API
  MAX_BYTES = 10.kilobytes

  rate_limit to: 30, within: 1.minute

  # POST /csp_reports
  def create
    report = JSON.parse(request.body.read(MAX_BYTES).to_s)['csp-report']
    return head :bad_request unless report.is_a?(Hash)

    logger.warn("CSP: #{directive(report)} blocked #{blocked(report)}")
    head :no_content
  rescue JSON::ParserError, TypeError, NoMethodError
    head :bad_request
  end

  private

  def directive(report)
    (report['effective-directive'] || report['violated-directive']).to_s[/\A[a-z-]+/] || 'unknown'
  end

  # "inline" and "eval", or the host of an address
  def blocked(report)
    value = report['blocked-uri'].to_s
    value[/\A[a-z-]+\z/] || value[%r{\A[a-z]+://[a-zA-Z0-9.:-]+}] || 'unknown'
  end
end

# frozen_string_literal: true

require 'test_helper'

class CspReportsControllerTest < ActionDispatch::IntegrationTest
  test 'pages send the policy, and the admin has its own' do
    get root_url
    policy = response.headers['Content-Security-Policy']
    assert_match(/script-src 'self' https:/, policy)
    assert_no_match(/script-src[^;]*unsafe/, policy)
    assert_match "object-src 'none'", policy

    sign_in users(:organization_admin)
    get '/admin'
    assert_response :success
    assert_nil response.headers['Content-Security-Policy']
  end

  test 'a report logs the rule and the host, not the page' do
    logs = StringIO.new
    CspReportsController.stubs(:logger).returns(Logger.new(logs))
    CspReportsController.any_instance.stubs(:logger).returns(Logger.new(logs))
    post_report('csp-report' => { 'effective-directive' => 'script-src-elem', 'blocked-uri' => 'https://evil.example/x.js?secret=1',
                                  'document-uri' => 'https://rubycommunity.africa/registrations/secret-token' })

    assert_response :no_content
    assert_match 'CSP: script-src-elem blocked https://evil.example', logs.string
    assert_no_match(/secret/, logs.string)
  end

  test 'anything else is refused' do
    ['not json', '[]', '"text"', ''].each do |body|
      post csp_reports_url, params: body, headers: { 'CONTENT_TYPE' => 'application/csp-report' }
      assert_response :bad_request, body.inspect
    end
  end

  private

  def post_report(report)
    post csp_reports_url, params: report.to_json, headers: { 'CONTENT_TYPE' => 'application/csp-report' }
  end
end

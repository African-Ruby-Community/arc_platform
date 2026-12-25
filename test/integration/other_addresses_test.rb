# frozen_string_literal: true

require 'test_helper'

class OtherAddressesTest < ActionDispatch::IntegrationTest
  test 'our other addresses lead to the same page on the main one' do
    %w[nairuby.org www.nairuby.org www.rubycommunity.africa].each do |other|
      host! other
      get '/events?page=2'
      assert_response :moved_permanently
      assert_equal 'https://rubycommunity.africa/events?page=2', response.location

      get '/'
      assert_equal 'https://rubycommunity.africa/', response.location
    end
  end

  test 'the main address and lookalikes are not redirected' do
    %w[rubycommunity.africa nairuby.org.example.com].each do |host|
      host! host
      get '/'
      assert_response :success
    end
  end

  test 'the health check answers on any address' do
    host! '172.18.0.5'
    get '/up'
    assert_response :success
  end
end

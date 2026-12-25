# frozen_string_literal: true

# POST /webhooks/ticketing: the ticketing site tells us about tickets sold,
# changed or cancelled. The contract is in issue #234, and any change to it needs
# a new version agreed with the ticketing site.
class TicketingWebhooksController < ActionController::API
  CONTRACT = 1
  MAX_BYTES = 64.kilobytes
  CLOCK_DIFFERENCE = 5.minutes
  SECRET_MIN_BYTES = 32
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  wrap_parameters false
  # Enough to resend a whole event: the rest is told to try again (429)
  rate_limit to: 300, within: 1.minute
  # In the order of the contract
  before_action :require_secret, :verify_size, :verify_signature, :verify_timestamp, :verify_payload, :set_event

  def create
    return ping if @payload['type'] == 'ping'

    update = TicketingUpdate.from_webhook(@payload)
    return reject(:unprocessable_content, "invalid: #{update.errors.attribute_names.join(', ')}") unless update.valid?

    first = TicketingDelivery.once(delivery_id) { queue(update) }
    head first ? :accepted : :ok
  rescue TypeError
    reject(:unprocessable_content, 'invalid payload')
  end

  private

  # perform_later returns false if it can't queue: the ticketing site must then
  # get an error, so it tries again
  def queue(update)
    ApplyTicketingUpdateJob.perform_later(@event, update.attributes) || raise('The ticket could not be queued')
  end

  # "Send test webhook": the event's admins see that it arrived
  def ping
    @event.update_columns(ticketing_tested_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- a date, whatever else the event needs
    head :ok
  end

  def require_secret
    reject(:service_unavailable, 'ARC_TICKETING_WEBHOOK_SECRET is missing or too short') if secrets.empty?
  end

  # The previous secret still works while both are set, to change it without
  # losing deliveries
  def secrets
    ENV.values_at('ARC_TICKETING_WEBHOOK_SECRET', 'ARC_TICKETING_WEBHOOK_SECRET_PREVIOUS')
       .select { |secret| secret.to_s.bytesize >= SECRET_MIN_BYTES }
  end

  def verify_size
    reject(:content_too_large, 'too large') if request.content_length.to_i > MAX_BYTES
  end

  def verify_signature
    given = request.headers['X-ARC-Signature'].to_s
    signed = "#{request.headers['X-ARC-Timestamp']}.#{request.raw_post}"
    valid = secrets.any? do |secret|
      ActiveSupport::SecurityUtils.secure_compare("sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, signed)}", given)
    end
    reject(:unauthorized, 'wrong signature') unless valid
  end

  def verify_timestamp
    sent_at = Integer(request.headers['X-ARC-Timestamp'], 10, exception: false)
    reject(:unauthorized, 'timestamp too far off') unless sent_at && (Time.current.to_i - sent_at).abs <= CLOCK_DIFFERENCE
  end

  def verify_payload
    return reject(:unprocessable_content, 'X-ARC-Delivery is not a UUID') unless delivery_id
    return reject(:unprocessable_content, 'not JSON') unless request.media_type == 'application/json'

    @payload = JSON.parse(request.raw_post)
    reject(:unprocessable_content, 'unsupported contract') unless @payload.is_a?(Hash) && @payload['contract'] == CONTRACT
  rescue JSON::ParserError
    reject(:unprocessable_content, 'not JSON')
  end

  def set_event
    data = @payload['data']
    slug = data['arc_event_slug'] if data.is_a?(Hash)
    @event = Event.find_by(slug:, registration_enabled: true) if slug.is_a?(String)
    reject(:unprocessable_content, 'unknown event, or its registration is off') unless @event
  end

  def delivery_id
    request.headers['X-ARC-Delivery'].to_s[UUID]
  end

  # The id is on both sites' logs, to find what went wrong
  def reject(status, reason)
    logger.warn("Ticketing webhook #{delivery_id || 'without id'} rejected: #{reason}")
    render json: { error: reason }, status:
  end
end

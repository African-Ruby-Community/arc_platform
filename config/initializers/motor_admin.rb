# frozen_string_literal: true

# Motor Admin sends an attached image as text and turns it into a file in
# wrap_io_params, but only after it has built the record from it. Attaching an
# image then fails with "io must be rewindable". This runs that step first.
#
# Still needed in motor-admin 0.5.0. To check a newer version, remove this file
# and run test/integration/motor_admin_uploads_test.rb.
Rails.application.config.to_prepare do
  Motor::DataController.prepend_before_action :wrap_io_params, only: %i[update create]
end

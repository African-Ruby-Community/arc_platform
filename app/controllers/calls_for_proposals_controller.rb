# frozen_string_literal: true

# Public call-for-proposals pages, made to be shared on social media while
# looking for speakers. No account needed to read them.
class CallsForProposalsController < ApplicationController
  skip_before_action :authenticate_user!

  # GET /cfp
  def index
    @open_cfps = Event.cfp_open.includes(:chapter).order(:cfp_closes_at)
    @upcoming_cfps = Event.cfp_opening_soon.includes(:chapter).order(:cfp_opens_at)
  end

  # GET /cfp/:id (event slug). Still works after the CFP closes, so shared links
  # don't break: the page then says it is closed and points to the event.
  def show
    @event = Event.published.where.not(cfp_opens_at: nil).find_by!(slug: params[:id])
  end
end

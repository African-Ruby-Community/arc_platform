# frozen_string_literal: true

require 'erb'

# Share links for social platforms. Plain links (no third-party scripts), so
# they also work in emails.
module SharingHelper
  def share_links(url:, text:)
    message = "#{text} #{url}"
    {
      x: "https://twitter.com/intent/tweet?#{{ text: text, url: url }.to_query}",
      linkedin: "https://www.linkedin.com/sharing/share-offsite/?#{{ url: url }.to_query}",
      facebook: "https://www.facebook.com/sharer/sharer.php?#{{ u: url }.to_query}",
      whatsapp: "https://wa.me/?#{{ text: message }.to_query}",
      telegram: "https://t.me/share/url?#{{ url: url, text: text }.to_query}",
      email: "mailto:?subject=#{ERB::Util.url_encode(text)}&body=#{ERB::Util.url_encode(message)}"
    }
  end

  # Same inline SVGs as the footer (brand icons in the Font Awesome font render
  # blank here, because the app forces icons to the "Free" font); email uses a
  # solid Font Awesome icon, which does load.
  SHARE_SVGS = {
    x: 'icons/x.svg', linkedin: 'icons/linkedin.svg', facebook: 'icons/facebook.svg',
    whatsapp: 'icons/whatsapp.svg', telegram: 'icons/telegram.svg'
  }.freeze

  def share_icon(network)
    return tag.i(class: 'fa-solid fa-envelope') if network == :email

    inline_svg(SHARE_SVGS.fetch(network), class: 'w-4 h-4')
  end
end

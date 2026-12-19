class ApplicationController < ActionController::Base
  include Pagy::Backend

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :switch_locale
  before_action :authenticate_user!
  after_action :keep_session_with_remember_cookie
  after_action :no_store_for_signed_in_pages

  # A form whose security token no longer matches the session (page left open, or the phone dropped the
  # session cookie and the remember cookie signed back in with a new session): say so instead of the raw 422.
  rescue_from ActionController::InvalidAuthenticityToken, with: :form_expired

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # A crisis logged as a guest joins the account that just signed in (or was just created).
  def after_sign_in_path_for(resource)
    if GuestEpisode.claim(session, resource)
      flash[:notice] = t("now.guest.saved")
      now_path
    else
      super
    end
  end

  helper_method :signups_open?, :official_instance?

  private

  # Runs before the controller's own callbacks: no locale yet, and nothing loaded from the URL.
  def form_expired
    switch_locale { redirect_back_or_to root_path, alert: t("form_expired") }
  end

  # The phone may drop a session cookie that has no expiry date; the remember cookie then signs back in with a
  # new session, and every form already on screen carries a token that no longer matches. A signed-in user
  # who asked to be remembered keeps the session as long as the remember cookie; the others keep a browser-
  # session cookie, so unticking "remember me" still means "forget me when the browser closes".
  def keep_session_with_remember_cookie
    request.session_options[:expire_after] = Devise.remember_for if cookies["remember_user_token"].present?
  end

  # Journal pages hold health data and forms: the browser keeps no copy (no disk cache, no back-forward
  # cache), so going back to a page always shows it fresh, with a token that matches the session.
  def no_store_for_signed_in_pages
    response.headers["Cache-Control"] = "no-store" if user_signed_in? && response.media_type == "text/html"
  end

  def signups_open? = Instance.signups_open?
  def official_instance? = Instance.official?

  # Scoped to the request: a bare `I18n.locale =` stays on the thread and leaks into the next request
  # served by it (other web pages, but also the API, which never sets a locale).
  def switch_locale(&action)
    I18n.with_locale(extract_locale || I18n.default_locale, &action)
  end

  def extract_locale
    parsed_locale = params[:locale] || session[:locale] || extract_locale_from_accept_language_header
    I18n.available_locales.map(&:to_s).include?(parsed_locale) ? parsed_locale : nil
  end

  def extract_locale_from_accept_language_header
    request.env["HTTP_ACCEPT_LANGUAGE"]&.scan(/^[a-z]{2}/)&.first
  end

  def default_url_options
    { locale: I18n.locale }
  end
end

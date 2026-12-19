require "test_helper"

# Forms whose security token no longer matches the session (page left open, session cookie dropped by the phone).
class ExpiredFormTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    @forgery = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
  end

  teardown { ActionController::Base.allow_forgery_protection = @forgery }

  test "an expired check-in shows the form again with the answers given, and saves nothing" do
    sign_in @user
    today = Date.current.iso8601

    assert_no_difference -> { @user.daily_checks.count } do
      patch daily_check_path(date: today, locale: "fr"), params: { authenticity_token: "stale", daily_check: { sleep: "fragmented", stress: "high", skipped_meal: "1", caffeine: "usual" } }
    end

    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /La page avait expiré/
    assert_select "input[type=radio][name='daily_check[sleep]'][value=fragmented][checked]"
    assert_select "input[type=radio][name='daily_check[stress]'][value=high][checked]"
    assert_select "input[type=checkbox][name='daily_check[skipped_meal]'][checked]"
    assert_select "input[name=authenticity_token]"
  end

  test "the form sent again from that page is saved" do
    sign_in @user
    today = Date.current.iso8601
    patch daily_check_path(date: today, locale: "fr"), params: { authenticity_token: "stale", daily_check: { sleep: "fragmented" } }
    token = css_select("form input[name=authenticity_token]").first["value"]

    assert_difference -> { @user.daily_checks.count }, 1 do
      patch daily_check_path(date: today, locale: "fr"), params: { authenticity_token: token, daily_check: { sleep: "fragmented", stress: "high", caffeine: "usual" } }
    end
    assert_response :redirect
  end

  test "another expired form goes back to its page with a message" do
    sign_in @user
    post triggers_path(locale: "en"), params: { authenticity_token: "stale" }, headers: { "Referer" => "http://www.example.com/en/account/triggers" }

    assert_redirected_to "http://www.example.com/en/account/triggers"
    assert_equal "The page had expired: nothing was saved. Check and send again.", flash[:alert]
  end

  test "signed-in pages are not kept by the browser, public ones may be" do
    get root_path(locale: "fr")
    assert_not_equal "no-store", response.headers["Cache-Control"]

    sign_in @user
    get daily_check_path(date: Date.current.iso8601, locale: "fr")
    assert_equal "no-store", response.headers["Cache-Control"]
  end
end

class RememberedSessionTest < ActionDispatch::IntegrationTest
  test "a remembered sign-in keeps the session cookie as long as the remember cookie" do
    post user_session_path(locale: "fr"), params: { user: { email: users(:one).email, password: "password123", remember_me: "1" } }
    assert_match(/_my_migraine_manager_session=[^\n]*expires=/i, session_cookie_header)
  end

  test "without remember me the session cookie ends with the browser" do
    post user_session_path(locale: "fr"), params: { user: { email: users(:one).email, password: "password123", remember_me: "0" } }
    assert_match(/_my_migraine_manager_session=/, session_cookie_header)
    assert_no_match(/_my_migraine_manager_session=[^\n]*expires=/i, session_cookie_header)
  end

  private

  def session_cookie_header = Array(response.headers["Set-Cookie"]).join("\n").lines.grep(/_my_migraine_manager_session/).join
end

# frozen_string_literal: true

require 'system_helper'

RSpec.describe "Mail Methods" do
  include AuthenticationHelper

  before do
    login_as_admin
    visit edit_admin_general_settings_path
  end

  context "edit" do
    before { click_link "Mail Method Settings" }

    it "only allows changing the mails_from setting" do
      fill_in 'mails_from', with: 'ofn@example.com'
      fill_in 'mail_bcc', with: 'bcc@example.com'

      click_button 'Update'
      expect(page).to have_content('successfully updated!')
    end

    it "sends a test email" do
      expect {
        click_button "Send test email"
        expect(page).to have_content "Test email sent."
      }.to change { ActionMailer::Base.deliveries.count }.by(1)
    end
  end
end

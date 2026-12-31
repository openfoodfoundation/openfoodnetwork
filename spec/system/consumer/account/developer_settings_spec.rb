# frozen_string_literal: true

require "system_helper"

RSpec.describe "Developer Settings" do
  include AuthenticationHelper
  include WebHelper

  describe "as a logged in user" do
    before do
      login_as user
      visit "/account"
    end

    context "when show_api_key_view is true" do
      let(:spree_api_key) { SecureRandom.hex(24) }
      let(:user) { create(:user, show_api_key_view: true, spree_api_key:) }

      it "shows the developer settings tab" do
        find("a", text: "DEVELOPER SETTINGS").click
        expect(page).to have_content "Developer Settings"
      end

      context "when the user has an api key" do
        before do
          find("a", text: "DEVELOPER SETTINGS").click
        end

        it "shows the api key" do
          expect(page).to have_input "api_key", with: spree_api_key
        end

        it "lets the user regenerate the api key" do
          click_button "Regenerate Key"
          expect(page).to have_content "Key generated"
          expect(page).to have_input "api_key", with: user.reload.spree_api_key
        end

        describe "Webhook Endpoints" do
          it "creates a new webhook endpoint and deletes it" do
            within "#webhook_endpoints" do
              within(:table_row, ["Order Cycle Opened"]) do
                fill_in "order_cycle_opened_webhook_endpoint_url", with: "https://url"

                click_button "Create"
                expect(page.document).to have_content "Webhook endpoint successfully created"
                expect(page).to have_content "https://url"

                accept_confirm do
                  click_button "Delete"
                end
              end
              expect(page.document).to have_content "Webhook endpoint successfully deleted"
              expect(page).not_to have_content "https://url"

              within(:table_row, ["Post webhook on Payment status change"]) do
                fill_in "payment_status_changed_webhook_endpoint_url", with: "https://url/payment"
                click_button "Create"
                expect(page.document).to have_content "Webhook endpoint successfully created"
                expect(page).to have_content "https://url/payment"

                accept_confirm do
                  click_button "Delete"
                end
              end

              expect(page.document).to have_content "Webhook endpoint successfully deleted"
              expect(page).not_to have_content "https://url/payment"
            end
          end
        end
      end
    end

    context "when show_api_key_view is false" do
      let(:user) { create(:user, show_api_key_view: false) }

      it "does not show the developer settings tab" do
        within("#account-tabs") do
          expect(page).not_to have_selector("a", text: "DEVELOPER SETTINGS")
        end
      end
    end
  end

  describe "webhook endpoint secrets" do
    let(:user) { create(:user, show_api_key_view: true) }
    let!(:webhook_endpoint) {
      user.webhook_endpoints.create!(url: "https://url", webhook_type: "order_cycle_opened")
    }

    before do
      login_as user
      visit "/account"
      find("a", text: "DEVELOPER SETTINGS").click
    end

    it "explains how to verify deliveries" do
      within "#webhook_endpoints" do
        expect(page).to have_content "Standard Webhooks"
      end
    end

    it "shows the secret generated with the endpoint" do
      within(:table_row, ["Order Cycle Opened"]) do
        expect(page).to have_input "webhook_endpoint_secret_#{webhook_endpoint.id}",
                                   with: webhook_endpoint.secret
      end
    end

    it "replaces the secret" do
      old_secret = webhook_endpoint.secret

      within(:table_row, ["Order Cycle Opened"]) do
        accept_confirm { click_button "Regenerate secret" }
      end

      expect(page.document).to have_content "Webhook secret replaced"
      expect(webhook_endpoint.reload.secret).not_to eq old_secret
      within(:table_row, ["Order Cycle Opened"]) do
        expect(page).to have_input "webhook_endpoint_secret_#{webhook_endpoint.id}",
                                   with: webhook_endpoint.secret
      end
    end

    context "when the endpoint has no secret yet" do
      # Endpoints created before signing was introduced have no secret.
      let!(:webhook_endpoint) {
        user.webhook_endpoints.create!(url: "https://url", webhook_type: "order_cycle_opened").
          tap { |endpoint| WebhookEndpoint.where(id: endpoint.id).update_all(secret: nil) }
      }

      it "generates a secret" do
        within(:table_row, ["Order Cycle Opened"]) do
          expect(page).not_to have_input "webhook_endpoint_secret_#{webhook_endpoint.id}"
          click_button "Generate secret"
        end

        expect(page.document).to have_content "Webhook secret generated"
        within(:table_row, ["Order Cycle Opened"]) do
          expect(page).to have_input "webhook_endpoint_secret_#{webhook_endpoint.id}",
                                     with: webhook_endpoint.reload.secret
        end
      end
    end
  end

  describe "when database encryption isn't configured" do
    let(:user) { create(:user, show_api_key_view: true) }

    before do
      # Instances without encryption keys can't store secrets.
      allow(WebhookEndpoint).to receive(:signing_available?).and_return(false)
      login_as user
      visit "/account"
      find("a", text: "DEVELOPER SETTINGS").click
    end

    it "warns that deliveries are not signed and still creates endpoints" do
      within "#webhook_endpoints" do
        expect(page).to have_content "Webhook signing is not available on this server"
        expect(page).not_to have_content "Each delivery is signed"

        within(:table_row, ["Order Cycle Opened"]) do
          fill_in "order_cycle_opened_webhook_endpoint_url", with: "https://url"
          click_button "Create"
        end
      end

      expect(page.document).to have_content "Webhook endpoint successfully created"
      within(:table_row, ["Order Cycle Opened"]) do
        expect(page).to have_content "https://url"
        expect(page).not_to have_button "Generate secret"
      end
      expect(user.webhook_endpoints.first.secret).to be_nil
    end
  end
end

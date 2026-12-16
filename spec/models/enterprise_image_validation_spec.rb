# frozen_string_literal: true

RSpec.describe "Enterprise image validation" do
  {
    enterprise: %i[logo promo_image white_label_logo],
    enterprise_group: %i[logo promo_image]
  }.each do |factory, fields|
    fields.each do |field|
      it "lists accepted formats for #{factory} #{field} in the current locale" do
        %i[en es].each do |locale|
          I18n.with_locale(locale) do
            record = build(factory)
            record.public_send(field).attach(
              Rack::Test::UploadedFile.new("spec/fixtures/files/logo.bmp", "image/bmp")
            )

            expect(record).not_to be_valid
            errors = record.errors.where(field, :content_type_invalid)
            message = I18n.t!("spree.admin.products.image_upload_error", fallback: false)
            expect(errors.map(&:message)).to eq(["— #{message}"])
            pattern = Spree::Image::ACCEPTED_CONTENT_TYPES.source
            expect(record.errors[field].join).not_to include(pattern)
          end
        end
      end

      it "accepts a PNG for #{factory} #{field}" do
        record = build(factory)
        record.public_send(field).attach(
          Rack::Test::UploadedFile.new("spec/fixtures/files/logo.png", "image/png")
        )
        expect(record).to be_valid
      end
    end
  end
end

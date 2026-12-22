# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tempfile"

# The documentation in swagger/v1.yaml is generated from the request specs in
# this folder. This spec generates it again and fails if it changed. The
# updated file is then already on disk, so you can review and commit it, and
# running this spec again passes.
RSpec.describe "API v1 documentation" do
  let(:docs) { Rails.root.join("swagger/v1.yaml") }

  it "is up to date" do
    committed_docs = docs.read

    # Coverage is reported by this run, not the nested one. On CI, Knapsack Pro
    # sets KNAPSACK_PRO_* variables for this run. The nested run would inherit
    # them and add Knapsack's hooks, which then fail.
    #
    # Spring could serve an app loaded before the database schema, as on CI
    # where `bin/rails db:schema:load` starts it. Boot a fresh app instead.
    #
    # Times in the examples depend on the time zone. Use the one CI uses.
    env = ENV.keys.grep(/\AKNAPSACK_PRO_/).index_with(nil).merge(
      "COVERAGE" => nil,
      "DISABLE_SPRING" => "1",
      "TIMEZONE" => "UTC",
    )
    output, status = Open3.capture2e(
      env,
      "./script/rswag", "spec/requests/api/v1/",
      chdir: Rails.root.to_s,
    )

    expect(status).to be_success, output

    # Older libyaml versions, like the one on CI, write a space after keys
    # without a value. Newer ones don't. Remove it so that both give the same.
    docs.write(docs.read.gsub(/ +$/, ""))

    expect(docs.read == committed_docs).to be(true), <<~MESSAGE
      The API documentation changed. Review it with `git diff swagger/v1.yaml`
      and commit it if the changes are intended.

      #{changes(committed_docs)}
    MESSAGE
  end

  # On CI, nobody can look at the generated file afterwards. Show the changes.
  def changes(committed_docs)
    Tempfile.create("v1.yaml") do |file|
      file.write(committed_docs)
      file.flush
      diff, _status = Open3.capture2e("diff", "-u", file.path, docs.to_s)
      diff
    end
  end
end

# frozen_string_literal: true

module WebHelper
  def have_input(name, opts = {})
    selector  = "[name='#{name}']"
    selector += "[placeholder='#{opts[:placeholder]}']" if opts.key? :placeholder

    visible = opts.key?(:visible) ? opts[:visible] : true

    element = page.all(selector, visible:).first
    expect(element.value).to eq(opts[:with]) if element && opts.key?(:with)

    have_selector selector, visible:
  end

  def select_by_value(value, options = {})
    from = options.delete :from
    page.find_by(id: from).find("option[value='#{value}']").select_option
  end

  def flash_message
    find('.flash .msg', visible: false).text(:all).strip
  end

  def handle_js_confirm(accept = true)
    page.execute_script "window.confirm = function(msg) { return #{!!accept}; }"
    yield
  end

  def pick_i18n_locale
    page.evaluate_script("I18n.locale;")
  end

  def get_i18n_translation(key = nil)
    page.evaluate_script("I18n.t('#{key}');")
  end

  # http://www.elabs.se/blog/53-why-wait_until-was-removed-from-capybara
  # Do not use this without good reason. Capybara's built-in waiting is very effective.
  def wait_until(secs = nil)
    require "timeout"
    Timeout.timeout(secs || Capybara.default_max_wait_time) do
      sleep(0.1) until value = yield
      value
    end
  end

  # Whether the browser actually decoded and rendered a client-side preview image (a blob: url,
  # eg. on the image edit page). A blocked image (eg. a blob: url missing from the CSP img-src
  # directive) still has a src but no size.
  def preview_image_rendered?
    script = <<~JS
      Array.from(document.images).some(
        (img) => img.src.startsWith('blob:') && img.naturalWidth > 0
      )
    JS
    page.evaluate_script(script)
  end

  def within_row(num, &)
    within("table.index tbody tr:nth-child(#{num})", &)
  end

  def select2_select(value, options)
    open_select2("#s2id_#{options[:from]}")

    search_select2(value, options) if options[:search]

    page.find(:xpath, '//body')
      .find(:css, '.select2-drop-active .select2-result-label',
            text: options[:select_text] || value)
      .click
  end

  # Type a search term and wait for the select2 to show results.
  #
  # A remote select2 sends a single (debounced) request per search term and
  # remembers the term it last queried for, so it never asks the server again for
  # the same input. If that one request fails to produce results, the dropdown is
  # stuck on "No matches found" and Capybara's retrying can't recover: nothing on
  # the page will ever change again. Closing and re-opening the select2 clears the
  # remembered term, so typing it again triggers a fresh request.
  def search_select2(value, options, attempts: 2)
    attempts.times do |attempt|
      if attempt.positive?
        close_select2
        open_select2("#s2id_#{options[:from]}") # re-opening clears the remembered term
      end

      select2_search_field.set(value)
      break if page.has_css?('.select2-drop-active .select2-result-label')
    end
  end

  def select2_search_field
    page.find(:xpath, '//body').find(:css, '.select2-drop-active input.select2-input, ' \
                                           '.select2-dropdown-open input.select2-input')
  end

  def open_select2(selector)
    page.find(selector).scroll_to(page.find(selector))
      .find(:css, '.select2-choice, .select2-search-field').click
  end

  def close_select2
    # A click outside the select2 container should close it
    page.find(:css, 'body').click
  end

  def click_on_select2(value, options)
    find("#s2id_#{options[:from]}").click
    find(:css, ".select2-result-label", text: options[:select_text] || value).click
  end

  def clear_select2(selector)
    page.find(selector).scroll_to(page.find(selector))
      .find(:css, '.select2-choice, .select2-search-field').click
    page.find(selector).scroll_to(page.find(selector))
      .find(:css, '.select2-choice, .select2-search-field').send_keys :backspace
    page.find(selector).scroll_to(page.find(selector))
      .find(:css, '.select2-choice, .select2-search-field').send_keys :backspace
    find("body").send_keys(:escape)
  end

  def request_monitor_finished(controller = nil)
    page.evaluate_script("#{angular_scope(controller)}.scope().RequestMonitor.loading == false")
  end

  def fill_in_tag(tag_name, selector = ".tags-input .tags input", expected_tag: tag_name)
    expect(page).to have_selector selector
    find(:css, selector).click
    find(:css, selector).set "#{tag_name}\n"
    expect(page).to have_selector ".tag-list .tag-item span", text: expected_tag
  end

  private

  # Takes an optional angular controller name eg: "LineItemsCtrl",
  # otherwise finds the first object in the DOM with an angular scope
  def angular_scope(controller = nil)
    element = controller ? "[ng-controller=#{controller}]" : '.ng-scope'
    "angular.element(document.querySelector('#{element}'))"
  end
end

require 'rails_helper'

RSpec.describe "RegularExpressionFlow" do
  describe 'Header examples dropdown' do
    before { visit root_path }

    it 'ensures legacy examples panel is removed and reference panel is present' do
      # The examples panel used to live in the page body; it was moved to the
      # header dropdown. Assert we don't have the legacy container and that the
      # reference panel is still present on the page.
      expect(page).to have_no_css 'div#examples-panel', visible: :all
      expect(page).to have_css 'div#reference-panel'
    end

  describe 'Examples provided via header dropdown' do
      before do
        # open header dropdown which now houses the examples
        find('button[data-regexp-examples-target="caretButton"]', wait: true).click
      end

      it 'lists example categories and allows switching between them' do
        # Example categories should render inside the header dropdown
        RegularExpression::Example.categories.each do |(cat, data)|
          expect(page).to have_css("button[data-header-category='#{cat.to_s.parameterize}']", text: data[:short])
        end

        first_category = RegularExpression::Example.categories.keys.first
        find("button[data-header-category='#{first_category.to_s.parameterize}']").click

        # ensure at least the first example's pattern is present in the header items
        first_ex = RegularExpression::Example.categories[first_category][:examples].first
        within('[data-regexp-examples-target="headerItemsScroll"]') do
          examples = all('button[data-regexp-examples-target="example"]', minimum: 1)
          patterns = examples.map { |el| el['data-pattern'].to_s }
          expect(patterns).to include(first_ex[:pattern])
        end
      end

      it 'applies an example from the header dropdown when clicked' do
        # choose a category (fallback to first)
        first_category = RegularExpression::Example.categories.keys.first
        find("button[data-header-category='#{first_category.to_s.parameterize}']", wait: true).click

        # Find and click the first example inside the header dropdown by matching its data-pattern
        first_ex = RegularExpression::Example.categories[first_category][:examples].first
        examples = all('[data-regexp-examples-target="example"]', minimum: 1)
        example = examples.find { |el| el['data-pattern'].to_s == first_ex[:pattern].to_s }
        expect(example).to be_present
        example.click

        # basic assertions: pattern was applied and match highlights appear
        expect(find('textarea#regular_expression_expression').value).to include(first_ex[:pattern])
        expect(page).to have_css 'mark', visible: :all
      end
    end
  end

  describe 'RegularExpressions UI (i18n)' do
    it 'switches UI to Japanese when toggling language from header' do
      visit root_path

      # Ensure there is a match result visible by applying a trivial example
      # so the match partial (with wrap/show labels) is rendered, then toggle
      # language and assert translations.
      find('textarea#regular_expression_expression').set('foo')
      find('textarea#regular_expression_test_string').set('foo')
      page.execute_script("document.querySelector('form[data-controller=\\\"regexp-form\\\"]') && document.querySelector('form[data-controller=\\\"regexp-form\\\"]').requestSubmit()")

      expect(page).to have_css('turbo-frame#regexp mark', text: 'foo')

      first('[data-test="locale-toggle"]').click

      # The locale toggle reloads the page; assert global header label changed to Japanese
      expect(page).to have_text(I18n.t('regular_expressions.header.lang_label', locale: :ja))

      # The editor is restored and the result is rendered again, now in Japanese
      within('turbo-frame#regexp') do
        expect(page).to have_css('mark', text: 'foo', wait: 5)
        expect(page).to have_text(I18n.t('regular_expressions.results.match_result_label', locale: :ja))
      end
    end
  end

  describe "Normal behavior: Matching and substitution" do
    before { visit root_path }

    it 'displays the initial view' do
      # Header section
      expect(page).to have_css 'span#example-link', text: 'Rubree'
      expect(page).to have_css 'p', text: I18n.t('regular_expressions.header.subtitle')
      expect(page).to have_css 'span#example-link', text: I18n.t('regular_expressions.header.try_example'), class: /text-blue-400/

      # Regular expression and options form
      expect(page).to have_css 'label', text: 'Your regular expression:'
      expect(page).to have_field 'regular_expression[regular_expression]', with: ''
      expect(page).to have_css 'span', text: 'Options:'
      expect(page).to have_field 'regular_expression[options]', with: ''

      # Test string and substitution form
      expect(page).to have_css 'label', text: 'Your test string:'
      expect(page).to have_field 'regular_expression[test_string]', with: ''
      expect(page).to have_css 'span', text: I18n.t('regular_expressions.form.substitution')
      expect(page).to have_field 'regular_expression[substitution_string]', with: ''

      # Output section (results and diagrams)
      expect(page).to have_css 'p', text: 'Railroad diagram will appear here'
      expect(page).to have_css 'p', text: 'Regexp test result will appear here'

      # Reference section (examples are now in the header dropdown)
      expect(page).to have_css 'span#reference-label', text: 'Regex Quick Reference'
      expect(page).to have_css 'div#reference-panel'

      # Footer section
      # check for the common fragment to avoid punctuation/quote style mismatches
      expect(page).to have_text(/Inspired by Michael Lovitt’s excellent/)
      expect(page).to have_css 'a', text: 'Rubular', class: /text-blue-700/
    end

    it 'applies an example and shows match/substitution results (fast)' do
      # click Try an example and assert the important outcomes only
      find('span#example-link', text: I18n.t('regular_expressions.header.try_example'), wait: true).click

      # test string should be populated with today's date fragment
      expect(find('textarea#regular_expression_test_string').value).to include(Date.today.strftime('%-m/%-d/%Y'))

      # the result frame should be present and contain the matched and substituted dates
      expect(page).to have_css 'turbo-frame#regexp', visible: :visible
      matched_date = Date.today.strftime('%-m/%-d/%Y')
      substituted_date = Date.today.strftime('%Y/%-m/%-d')
      expect(page).to have_css 'mark', text: matched_date
      expect(page).to have_css 'mark', text: substituted_date
    end

    it 'header interactions: reset, dice, caret and dropdown (fast)' do
      # clicking Rubree resets inputs
      find('span#example-link', text: I18n.t('regular_expressions.header.try_example')).click
      find('span#example-link', text: 'Rubree').click
      expect(find('textarea#regular_expression_expression').value).to eq('')
      expect(find('textarea#regular_expression_test_string').value).to eq('')

      # dice button briefly animates — avoid relying on hover/tooltips by invoking click via JS
      # This removes fragile UI microinteraction dependency (tooltips, hover) from the test.
      page.execute_script("document.querySelector('button[data-regexp-examples-target=\"diceButton\"]').click()")
      expect(page).to have_css('button[data-regexp-examples-target="diceButton"].animate-bounce', wait: 0.8)

      # caret opens dropdown and scroll container exists
      find('button[data-regexp-examples-target="caretButton"]', wait: true).click
      selector = '[data-regexp-examples-target="headerScroll"]'
      expect(page).to have_selector(selector, visible: :visible)
      expect(page).to have_css("#{selector} button", minimum: 1)
    end
  end

  describe "Regex Syntax: Named capture groups" do
    before { visit root_path }

    it "matches with valid Ruby-style named group" do
      fill_in "regular_expression[regular_expression]", with: '(?<word>foo)'
      fill_in "regular_expression[test_string]", with: 'foo bar foo'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', count: 2, class: /bg-blue-200/

      # Match groups section
      expect(page).to have_css 'label', text: 'Match 1', class: /text-yellow-400/
      expect(page).to have_css 'span.bg-yellow-200', text: 'word', count: 2
      expect(page).to have_css 'code.text-white', text: 'foo', count: 2
      expect(page).to have_css 'label', text: 'Match 2', class: /text-yellow-400/
    end

    it "shows error for Python-style named group syntax" do
      fill_in "regular_expression[regular_expression]", with: '(?P<name>Alice)'
      fill_in "regular_expression[test_string]", with: 'Alice'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: undefined group option:', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end

    it "shows error for malformed named group" do
      fill_in "regular_expression[regular_expression]", with: '(?<nameAlice)'
      fill_in "regular_expression[test_string]", with: 'Alice'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: invalid group name', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end
  end

  describe "Regex Syntax: Character classes" do
    before { visit root_path }

    it "matches using valid character class [abc]" do
      fill_in "regular_expression[regular_expression]", with: '[abc]'
      fill_in "regular_expression[test_string]", with: 'cab'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'c', class: /bg-blue-200/
      expect(page).to have_css 'mark', text: 'a', class: /bg-blue-200/
      expect(page).to have_css 'mark', text: 'b', class: /bg-blue-200/
    end

    it "shows error for unterminated character class" do
      fill_in "regular_expression[regular_expression]", with: '[abc'
      fill_in "regular_expression[test_string]", with: 'abc'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: premature end of char-class:', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end

    it "shows error for invalid range in character class" do
      fill_in "regular_expression[regular_expression]", with: '[z-a]'
      fill_in "regular_expression[test_string]", with: 'abc'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: empty range in char class:', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end
  end

  describe "Regex Syntax: Grouping and parentheses" do
    before { visit root_path }

    it "matches with valid grouping (abc)" do
      fill_in "regular_expression[regular_expression]", with: '(abc)'
      fill_in "regular_expression[test_string]", with: 'abc abc'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'abc', count: 2, class: /bg-blue-200/

      # Match groups section
      expect(page).to have_css 'label', text: 'Match 1', class: /text-blue-300/
      expect(page).to have_css 'span.text-white', text: '1.', count: 2
      expect(page).to have_css 'code.text-white', text: 'abc', count: 2
      expect(page).to have_css 'label', text: 'Match 2', class: /text-blue-300/
    end

    it "shows error for unmatched open parenthesis" do
      fill_in "regular_expression[regular_expression]", with: '(abc'
      fill_in "regular_expression[test_string]", with: 'abc'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: end pattern with unmatched parenthesis:', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end

    it "shows error for unmatched close parenthesis" do
      fill_in "regular_expression[regular_expression]", with: 'abc)'
      fill_in "regular_expression[test_string]", with: 'abc'

      # Railroad diagram section
      expect(page).to have_css 'div', text: 'Invalid pattern: unmatched close parenthesis:', class: /bg-red-100/

      # Match result section
      expect(page).to have_css 'div', text: 'Invalid regular expression.', class: /bg-red-100/
    end

    it "captures groups correctly in nested parentheses" do
      fill_in "regular_expression[regular_expression]", with: '(abc (def))'
      fill_in "regular_expression[test_string]", with: 'abc def'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'abc', class: /bg-blue-200/
      expect(page).to have_css 'mark', text: 'def', class: /bg-blue-200/
    end

    it "shows empty-string captures alongside non-empty ones" do
      # (a*) matches "" (empty) and (b) matches "b" — group 1 must be shown even though it is ""
      fill_in "regular_expression[regular_expression]", with: '(a*)(b)'
      fill_in "regular_expression[test_string]", with: 'b'

      # Both capture entries must appear; group 1 has an empty code element
      expect(page).to have_css 'span.text-white', text: '1.'
      expect(page).to have_css 'span.text-white', text: '2.'
      expect(page).to have_css 'code.text-white', text: 'b'
    end

    it "shows nil captures (optional group that did not participate)" do
      # (a)? does not participate → nil capture → shown as nil, as MatchData does
      fill_in "regular_expression[regular_expression]", with: '(a)?(b)'
      fill_in "regular_expression[test_string]", with: 'b'

      expect(page).to have_css 'tr', text: /1\.\s*nil/
      expect(page).to have_css 'tr', text: /2\.\s*b/
    end

    it 'correctly matches and highlights captures for non-ASCII (multibyte) named capture groups' do
      visit root_path

      # use precise selectors for the textareas
      find('textarea#regular_expression_expression').set('(?<名前>foo)')
      find('textarea#regular_expression_test_string').set('foo')

      # Submit the form via JS to mimic the real app behavior
      page.execute_script("document.querySelector('form[data-controller=\\\"regexp-form\\\"]') && document.querySelector('form[data-controller=\\\"regexp-form\\\"]').requestSubmit()")

      within('turbo-frame#regexp') do
        expect(page).to have_no_css('div.bg-red-100', wait: 5)
        expect(page).to have_css('mark', text: 'foo')
      end
    end
  end

  describe "Matching behavior with test string" do
    before { visit root_path }

    it "highlights matches when present" do
      fill_in "regular_expression[regular_expression]", with: 'foo'
      fill_in "regular_expression[test_string]", with: 'foo bar foo'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', count: 2, class: /bg-blue-200/
    end

    it "shows 'No matches.' when pattern does not match" do
      fill_in "regular_expression[regular_expression]", with: 'foo'
      fill_in "regular_expression[test_string]", with: 'bar'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'div', text: 'No matches.', class: /bg-red-100/
    end
  end

  describe "Substitution functionality" do
    before { visit root_path }

    it "performs substitution using backreference \\1" do
      fill_in "regular_expression[regular_expression]", with: '(foo)'
      fill_in "regular_expression[test_string]", with: 'foo foo'
      fill_in "regular_expression[substitution_string]", with: '\\1!'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', count: 2, class: /bg-blue-200/

      # Substitution result section
      expect(page).to have_css 'mark', text: 'foo!', count: 2, class: /bg-green-300/
    end

    it "performs substitution with multiple groups" do
      fill_in "regular_expression[regular_expression]", with: '(foo)(bar)'
      fill_in "regular_expression[test_string]", with: 'foobar'
      fill_in "regular_expression[substitution_string]", with: '\\2\\1'

      # Match result section
      expect(page).to have_css 'mark', text: 'foobar', class: /bg-blue-200/

      # Substitution result section
      expect(page).to have_css 'mark', text: 'barfoo', class: /bg-green-300/
    end

    it "ignores invalid backreference \\2 in substitution" do
      fill_in "regular_expression[regular_expression]", with: '(foo)'
      fill_in "regular_expression[test_string]", with: 'foo'
      fill_in "regular_expression[substitution_string]", with: '\\2!'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', class: /bg-blue-200/

      # Substitution result section
      expect(page).to have_css 'mark', text: 'foo!', count: 0
    end
  end

  describe "Input validation" do
    before { visit root_path }

    it "shows message when both fields are empty" do
      fill_in "regular_expression[regular_expression]", with: ''
      fill_in "regular_expression[test_string]", with: ''

      # Railroad diagram section
      expect(page).to have_css 'p', text: 'Railroad diagram will appear here'

      # Match result section
      expect(page).to have_css 'p', text: 'Regexp test result will appear here'
    end

    it "shows message when only test string is empty" do
      fill_in "regular_expression[regular_expression]", with: 'abc'
      fill_in "regular_expression[test_string]", with: ''

      # Railroad diagram section
      expect(page).to have_css 'svg'

  # Match result section
  expect(page).to have_css 'p', text: I18n.t('regular_expressions.results.please_enter')
    end

    it "shows message when only regex pattern is empty" do
      fill_in "regular_expression[regular_expression]", with: ''
      fill_in "regular_expression[test_string]", with: 'abc'

      # Railroad diagram section
      expect(page).to have_css 'p', text: 'Railroad diagram will appear here'

      # Match result section
      expect(page).to have_css 'p', text: I18n.t('regular_expressions.results.please_enter')
    end
  end

  describe "Ruby code display functionality", :js do
    before do
      visit root_path
      find('span#example-link', text: I18n.t('regular_expressions.header.try_example')).click
    end

    it "shows and hides Ruby code block when toggling the code pill" do
      # Ruby code display section
      # The toggle is now a pill control with an accessible label (sr-only) and role="button".
      label_text = I18n.t('regular_expressions.results.ruby_code_label')
      label_el = find('label', text: label_text)
      toggle_button = label_el.find('[role="button"]')

      # initially collapsed
      expect(toggle_button['aria-expanded']).to eq 'false'
      expect(page).to have_no_css('div[x-show="show"]', visible: :visible)

      # open
      toggle_button.click
      expect(toggle_button['aria-expanded']).to eq 'true'
      expect(page).to have_css('div[x-show="show"]', visible: :visible)

      # close
      toggle_button.click
      expect(toggle_button['aria-expanded']).to eq 'false'
      expect(page).to have_no_css('div[x-show="show"]', visible: :visible)
    end
  end

  describe "Regex options: Flags (i, m, x) behavior" do
    before { visit root_path }

    it "enables case-insensitive matching with 'i' option" do
      fill_in "regular_expression[regular_expression]", with: 'foo'
      fill_in "regular_expression[test_string]", with: 'FOO'
      fill_in "regular_expression[options]", with: 'i'

      # Match result section
      expect(page).to have_css 'mark', text: 'FOO', class: /bg-blue-200/
    end

    it "enables multiline matching with 'm' option" do
      fill_in "regular_expression[regular_expression]", with: '^foo'
      fill_in "regular_expression[test_string]", with: "bar\nfoo"
      fill_in "regular_expression[options]", with: 'm'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', class: /bg-blue-200/
    end

    it "enables extended mode (allow comments/spaces) with 'x' option" do
      fill_in "regular_expression[regular_expression]", with: "f o o # match foo"
      fill_in "regular_expression[test_string]", with: 'foo'
      fill_in "regular_expression[options]", with: 'x'

      # Match result section
      expect(page).to have_css 'mark', text: 'foo', class: /bg-blue-200/
    end

    it "enables multiple flags together" do
      fill_in "regular_expression[regular_expression]", with: "^foo"
      fill_in "regular_expression[test_string]", with: "FOO\nfoo"
      fill_in "regular_expression[options]", with: 'im'

      # Railroad diagram section
      expect(page).to have_css 'svg'

      # Match result section
      expect(page).to have_css 'mark', text: 'FOO', class: /bg-blue-200/
      expect(page).to have_css 'mark', text: 'foo', class: /bg-blue-200/
    end
  end

  describe "Match result display options", :js do
    before do
      visit root_path
      page.execute_script("localStorage.clear()")
      visit current_path
    end

    it "toggles Wrap words option and checks applied CSS classes" do
      fill_in "regular_expression[regular_expression]", with: 'foo'
      fill_in "regular_expression[test_string]", with: 'foo bar foo'

      # Match result section
      wrap_checkbox = find('input[type=checkbox][x-model=wrap]')
      expect(wrap_checkbox).to be_checked

      match_result_div = all('div.bg-gray-900', text: /foo/).find do |el|
        el[:class].include?('whitespace-pre-wrap')
      end
      expect(match_result_div).not_to be_nil
      expect(match_result_div[:class]).to include('break-words')

      wrap_checkbox.uncheck
      expect(wrap_checkbox).not_to be_checked

      match_result_div_after = all('div.bg-gray-900', text: /foo/).find do |el|
        el[:class].include?('whitespace-pre')
      end
      expect(match_result_div_after).not_to be_nil
      expect(match_result_div[:class]).to include('overflow-x-auto')
    end

    it "toggles Show invisibles option and verifies visibility of line breaks" do
      fill_in "regular_expression[regular_expression]", with: 'foo'
      fill_in "regular_expression[test_string]", with: "foo bar foo\nfoo bar foo"

      # Match result section
      show_invisibles_checkbox = find('input[type=checkbox][x-model=showInvisibles]')
      show_invisibles_checkbox.uncheck
      expect(show_invisibles_checkbox).not_to be_checked

      expect(page).to have_no_text 'foo bar foo⏎'

      show_invisibles_checkbox.check
      expect(show_invisibles_checkbox).to be_checked

      expect(page).to have_text 'foo bar foo⏎'
    end
  end

  describe 'Regex Quick Reference' do
    before { visit root_path }

    it 'displays section titles and code examples correctly' do
      RegularExpression::Reference.sections.each do |section|
        expect(page).to have_text(section[:title])

        section[:items].each do |code, description|
          expect(page).to have_text(code)
          expect(page).to have_text(description)
          expect(page).to have_css "code", text: code
        end
      end
    end
  end

  describe "Match groups and substitution" do
    before { visit root_path }

    it "shows both groups when a name is used twice" do
      fill_in "regular_expression_test_string", with: "xy"
      fill_in "regular_expression_expression", with: "(?<a>x)(?<a>y)"

      expect(page).to have_css('tr', text: /a\s*x/)
      expect(page).to have_css('tr', text: /a\s*y/)
    end

    it "numbers every match and tells nil apart from an empty string" do
      fill_in 'regular_expression_expression', with: '(?<n>\\d)?(?<e>)x'
      fill_in 'regular_expression_test_string', with: 'x 1x'

      expect(page).to have_css('td', text: '""', count: 2)
      expect(page).to have_css('td', text: 'nil', count: 1)
      expect(page).to have_text('Match 2')
    end

    it "shows the groups even when every one of them is nil" do
      fill_in 'regular_expression_expression', with: '(x)?'
      fill_in 'regular_expression_test_string', with: 'ab'

      expect(page).to have_text('Match 3')
      expect(page).to have_css('td', text: 'nil', count: 3)
    end

    it "applies a replacement that consists of spaces only" do
      fill_in 'regular_expression_expression', with: 'o'
      fill_in 'regular_expression_test_string', with: 'foo'
      fill_in 'regular_expression_substitution', with: ' '

      expect(page).to have_css('mark.bg-green-300', count: 2)
    end

    it "shows Ruby's error for an undefined group name" do
      fill_in 'regular_expression_expression', with: 'o'
      fill_in 'regular_expression_test_string', with: 'foo'
      fill_in 'regular_expression_substitution', with: '\\k<b>'

      expect(page).to have_text('undefined group name reference: b')
    end
  end

  describe "Remembering the escape checkbox" do
    let(:box) { 'regular_expression_interpret_escapes' }

    before do
      visit root_path
      fill_in 'regular_expression_test_string', with: 'a\\tb'
    end

    it "keeps the choice over a reload" do
      check box
      visit root_path

      expect(page).to have_checked_field(box)
    end

    it "is set by an example written with escapes, without changing the choice" do
      click_button 'Regex Examples'
      find('[data-header-category="escape-sequences"]').click
      within('[data-regexp-examples-target="headerItemsScroll"]') { first('button[data-pattern]').click }

      expect(page).to have_checked_field(box)
      expect(page).to have_field('regular_expression_test_string', with: 'a\\tb')

      visit root_path
      expect(page).to have_unchecked_field(box, visible: :all)
    end

    it "gives way to a permalink without changing the choice" do
      check box
      visit "#{root_path}?p=#{Base64.urlsafe_encode64({ r: 'a', t: 'a' }.to_json, padding: false)}"
      # Unchecked and with nothing to interpret, the box is hidden.
      expect(page).to have_unchecked_field(box, visible: :hidden)

      visit root_path
      expect(page).to have_checked_field(box)
    end
  end

  describe "ReDoS check" do
    before { visit root_path }

    def check(pattern, options: nil)
      fill_in 'regular_expression_expression', with: pattern
      fill_in 'regular_expression_options', with: options if options
      find_by_id('redos-tab').click
    end

    it "keeps the empty message level with the diagram's when the tab changes" do
      middle = <<~JS
        (() => {
          const text = [...document.querySelectorAll('#diagram-panel p, #redos-panel p')].find((p) => p.offsetParent !== null);
          const box = text.getBoundingClientRect();
          // In the page, not in the window: clicking the tab may scroll it, depending on the driver.
          return box.top + window.scrollY + box.height / 2;
        })()
      JS
      expect(page).to have_text('Railroad diagram will appear here.')
      in_diagram = page.evaluate_script(middle)
      find_by_id('redos-tab').click
      expect(page).to have_text('Enter a pattern to check it.')

      expect(page.evaluate_script(middle)).to eq(in_diagram)
    end

    it "shows the verdict, the attack string and how long this Ruby takes" do
      check '^(a|a)*$'

      within('#redos-panel') do
        expect(page).to have_text('Vulnerable', wait: 30)
        expect(page).to have_text('exponential')
        expect(page).to have_text('"a" * 31')
        expect(page).to have_css('mark', text: 'a')
        expect(page).to have_text(/<?\d+ ms \(\d+ chars\)/, wait: 10)
      end
    end

    it "says when this Ruby cannot finish the attack string" do
      check '(a)\\1*$'

      within('#redos-panel') do
        expect(page).to have_text('Over 1 second', wait: 30)
        expect(page).to have_text('⛔ Vulnerable')
      end
    end

    it "shows a safe pattern without an attack string, and copies it with its options" do
      check '/users/\\d+', options: 'mix'

      within('#redos-panel') do
        expect(page).to have_text('Safe (linear)', wait: 30)
        expect(page).to have_no_text('Attack string')
      end

      page.execute_script(<<~JS)
        navigator.clipboard.writeText = (text) => { window.copiedPattern = text; return Promise.resolve(); };
        document.querySelector('#redos-panel a').addEventListener('click', (event) => event.preventDefault());
      JS
      click_link 'Copy and open recheck'
      expect(page.evaluate_script('window.copiedPattern')).to eq('//users/\\d+/imx')
    end

    it "does not repeat the verdict when recheck names no complexity" do
      check 'abc'

      within('#redos-panel') do
        expect(page).to have_text('✅ Safe', wait: 30)
        expect(page).to have_no_text(/safe.*safe/i)
      end
    end

    it "words the verdict in Japanese" do
      visit root_path(locale: 'ja')
      check '\\d+$'

      within('#redos-panel') do
        expect(page).to have_text('脆弱（2次の多項式時間）', wait: 30)
        expect(page).to have_text('recheck（理論）')
      end
    end

    it "reports syntax recheck does not support as unknown" do
      check '/\\*(?~\\*/)*\\*/'

      within('#redos-panel') do
        expect(page).to have_text('Unknown', wait: 30)
      end
    end

    it "says when the checker cannot be loaded" do
      page.execute_script("window.Worker = class { constructor() { throw new Error('blocked worker'); } };")
      check '^a$'

      within('#redos-panel') do
        expect(page).to have_css('[role="alert"]', text: 'blocked worker')
        expect(page).to have_link('Copy and open recheck')
      end
    end

    it "checks again by itself after the pattern changes" do
      check '^\\d+$'
      within('#redos-panel') { expect(page).to have_text('Safe', wait: 30) }

      fill_in 'regular_expression_expression', with: '^(a|a)*$'
      within('#redos-panel') { expect(page).to have_text('Vulnerable', wait: 30) }
    end

    it "says a pattern cannot be read yet instead of judging it" do
      check '(a+'

      within('#redos-panel') do
        expect(page).to have_text('recheck cannot read this pattern yet', wait: 30)
        expect(page).to have_no_text('Unknown')
      end
    end

    it "keeps the result while only the test string changes" do
      check '^\\d+$'
      within('#redos-panel') { expect(page).to have_text('Safe', wait: 30) }

      fill_in 'regular_expression_test_string', with: '123'
      expect(page).to have_css('mark', text: '123')
      expect(page).to have_css('#redos-tab[aria-selected="true"]')
      within('#redos-panel') { expect(page).to have_text('Safe') }
    end

    it "asks for a pattern first, and switches back to the diagram" do
      find_by_id('redos-tab').click
      within('#redos-panel') { expect(page).to have_text('Enter a pattern to check it.') }

      find_by_id('diagram-tab').click
      expect(page).to have_text('Railroad diagram will appear here')
      expect(page).to have_no_css('#redos-panel')
    end
  end

  describe "Switching the language" do
    def switch_language
      find('[data-test="locale-toggle"]').click
      expect(page).to have_text('テスト文字列')
    end

    it "keeps what was typed without putting it in the URL" do
      visit root_path
      fill_in 'regular_expression_expression', with: '(o+)'
      fill_in 'regular_expression_test_string', with: 'foo\\t'
      fill_in 'regular_expression_options', with: 'i'
      fill_in 'regular_expression_substitution', with: '0'
      check 'regular_expression_interpret_escapes'
      switch_language

      expect(page).to have_field('regular_expression_expression', with: '(o+)')
      expect(page).to have_field('regular_expression_test_string', with: 'foo\t')
      expect(page).to have_field('regular_expression_options', with: 'i')
      expect(page).to have_field('regular_expression_substitution', with: '0')
      expect(page).to have_checked_field('regular_expression_interpret_escapes')
      expect(page).to have_css('mark.bg-green-300', text: '0')
      expect(page.current_url).not_to include('foo', '#p=')
    end

    it "prefers what was typed over the permalink the page was opened with" do
      data = Base64.urlsafe_encode64({ r: 'a', t: 'before' }.to_json, padding: false)
      visit "#{root_path}#p=#{data}"
      expect(page).to have_field('regular_expression_test_string', with: 'before')
      fill_in 'regular_expression_test_string', with: 'after'
      switch_language

      expect(page).to have_field('regular_expression_test_string', with: 'after')
    end
  end

  describe "Sharing a long test string" do
    it "copies a link" do
      visit root_path
      page.execute_script(<<~JS)
        navigator.clipboard.writeText = (text) => { window.sharedLink = text; return Promise.resolve(); };
        document.getElementById('regular_expression_test_string').value = 'a'.repeat(300000);
      JS
      find('[data-action="click->permalink#share"]').click

      expect(page.evaluate_script('window.sharedLink?.length || 0')).to be > 400_000
    end
  end

  describe "A match that takes too long" do
    before { visit root_path }

    it "explains that it was stopped and keeps the diagram" do
      fill_in 'regular_expression_test_string', with: "#{'a' * 40}!"
      fill_in 'regular_expression_expression', with: '^(a|a?)+\\1$'

      expect(page).to have_text('The match took too long and was stopped', wait: 20)
      expect(page).to have_css('svg.railroad-diagram')
    end
  end

  describe "Escape sequences in the test string" do
    before { visit root_path }

    let(:checkbox) { 'regular_expression_interpret_escapes' }

    it "takes them literally by default and converts them when asked to" do
      fill_in 'regular_expression_expression', with: '\\\\n'
      fill_in 'regular_expression_test_string', with: 'C:\\new'
      expect(page).to have_css('mark', text: '\\n')

      check checkbox
      expect(page).to have_text('No matches')
    end

    it "keeps the choice in a permalink" do
      data = Base64.urlsafe_encode64({ r: '\\t', t: 'a\\tb', e: 1 }.to_json, padding: false)
      visit "#{root_path}#p=#{data}"

      expect(page).to have_checked_field(checkbox)
      expect(page).to have_css('mark', count: 1)
    end

    it "offers the box only when the test string has an escape sequence" do
      fill_in 'regular_expression_test_string', with: 'plain'
      expect(page).to have_no_field(checkbox)

      fill_in 'regular_expression_test_string', with: 'a\\tb'
      expect(page).to have_field(checkbox)

      check checkbox
      fill_in 'regular_expression_test_string', with: 'plain'
      expect(page).to have_checked_field(checkbox)
    end

    it "unchecks the box when an example is applied" do
      fill_in 'regular_expression_test_string', with: 'a\\tb'
      check checkbox
      find('[data-action*="selectExample"]', match: :first, visible: :all).execute_script('this.click()')

      expect(page).to have_unchecked_field(checkbox, visible: :all)
    end
  end

  describe "Permalink functionality" do
    before { visit root_path }

    describe "Share button" do
      it "exists and is clickable" do
        # Verify share button is present
        expect(page).to have_css('button[data-action="click->permalink#share"]')
      end
    end

    describe "Loading from permalink URL" do
      it "loads form data from valid permalink parameter" do
        # Create a permalink with encoded data
        data = {
          r: 'foo',
          t: 'foo bar foo',
          o: 'i',
          s: 'bar'
        }
        json = data.to_json
        base64 = Base64.strict_encode64(json)
        url_safe = base64.tr('+/', '-_').tr('=', '')

        visit "#{root_path}?p=#{url_safe}"

        # Verify form fields are populated
        expect(find('textarea#regular_expression_expression').value).to eq('foo')
        expect(find('textarea#regular_expression_test_string').value).to eq('foo bar foo')
        expect(find('input#regular_expression_options').value).to eq('i')
        expect(find('input#regular_expression_substitution').value).to eq('bar')

        # Verify results are displayed (form was auto-submitted)
        expect(page).to have_css('mark', text: 'foo', wait: 3)
      end

      it "handles permalink with only pattern and test" do
        data = {
          r: 'test',
          t: 'test string'
        }
        json = data.to_json
        base64 = Base64.strict_encode64(json)
        url_safe = base64.tr('+/', '-_').tr('=', '')

        visit "#{root_path}?p=#{url_safe}"

        expect(find('textarea#regular_expression_expression').value).to eq('test')
        expect(find('textarea#regular_expression_test_string').value).to eq('test string')
        expect(find('input#regular_expression_options').value).to eq('')
        expect(find('input#regular_expression_substitution').value).to eq('')
      end

      it "handles invalid permalink gracefully" do
        # Visit with invalid/corrupted permalink
        visit "#{root_path}?p=invalid-data-12345"

        # Should show empty form (no crash)
        expect(find('textarea#regular_expression_expression').value).to eq('')
        expect(find('textarea#regular_expression_test_string').value).to eq('')
      end

      it "handles empty permalink parameter" do
        visit "#{root_path}?p="

        # Should show empty form
        expect(find('textarea#regular_expression_expression').value).to eq('')
        expect(find('textarea#regular_expression_test_string').value).to eq('')
      end

      it "preserves UTF-8 characters in permalink" do
        data = {
          r: '日本語',
          t: 'テスト文字列'
        }
        json = data.to_json
        bytes = json.encode('UTF-8').bytes
        base64 = Base64.strict_encode64(bytes.pack('C*'))
        url_safe = base64.tr('+/', '-_').tr('=', '')

        visit "#{root_path}?p=#{url_safe}"

        expect(find('textarea#regular_expression_expression').value).to eq('日本語')
        expect(find('textarea#regular_expression_test_string').value).to eq('テスト文字列')
      end
    end

    describe "Fragment permalinks" do
      def encode(data)
        Base64.urlsafe_encode64(data.to_json, padding: false)
      end

      def pattern_value
        find('textarea#regular_expression_expression').value
      end

      it "loads form data when the app is opened with the link" do
        visit "about:blank"
        visit "#{root_path}#p=#{encode(r: 'foo', t: 'foo bar')}"

        expect(page).to have_css('mark', text: 'foo', wait: 3)
        expect(pattern_value).to eq('foo')
      end

      it "loads a link pasted into an open tab and clears fields it does not carry" do
        fill_in 'regular_expression_options', with: 'i'

        execute_script("window.location.hash = arguments[0]", "p=#{encode(r: 'bar', t: 'bar')}")

        expect(page).to have_css('mark', text: 'bar', wait: 3)
        expect(pattern_value).to eq('bar')
        expect(find('input#regular_expression_options').value).to eq('')
      end

      it "puts the data in the fragment when sharing" do
        fill_in 'regular_expression_expression', with: 'foo'
        execute_script("navigator.clipboard.writeText = (text) => { window.sharedUrl = text; return Promise.resolve(); }")

        find('button[data-action="click->permalink#share"]').click

        shared = URI.parse(evaluate_script("window.sharedUrl"))
        expect(shared.query).to be_nil
        expect(shared.fragment).to eq("p=#{encode(r: 'foo')}")
      end

      it "keeps the fragment when switching the language" do
        fragment = "p=#{encode(r: 'foo', t: 'foo')}"
        execute_script("window.location.hash = arguments[0]", fragment)

        find('[data-test="locale-toggle"]').click

        expect(page).to have_current_path(/locale=/, url: true, wait: 3)
        expect(URI.parse(current_url).fragment).to eq(fragment)
        expect(pattern_value).to eq('foo')
      end
    end

    describe "Round-trip: Encode and decode" do
      it "can encode form state to URL and decode it back" do
        # Manually construct a permalink URL (simulating what share button would create)
        data = {
          r: 'test',
          t: 'test string',
          o: 'im'
        }
        json = data.to_json
        base64 = Base64.strict_encode64(json)
        url_safe = base64.tr('+/', '-_').tr('=', '')

        visit "#{root_path}?p=#{url_safe}"

        # Verify form is restored from URL parameter
        expect(find('textarea#regular_expression_expression').value).to eq('test')
        expect(find('textarea#regular_expression_test_string').value).to eq('test string')
        expect(find('input#regular_expression_options').value).to eq('im')
      end
    end
  end
end

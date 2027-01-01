require 'rails_helper'

RSpec.describe "Match steps" do
  def steps_counter
    find('[data-match-steps-target="counter"]').text
  end

  before do
    visit root_path
    fill_in 'regular_expression[regular_expression]', with: '(a|ab)c'
    fill_in 'regular_expression[test_string]', with: 'abc'
  end

  it 'starts at the first step and leaves the diagram bare until the replay is used' do
    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A1 / \d+\z})
    expect(page).to have_css('[data-match-steps-target="string"] .step-cursor', text: 'a')
    expect(page).to have_css('.step-halo.step-halo-hidden', visible: :all)
    expect(page).to have_no_css('.step-halo:not(.step-halo-hidden)')
  end

  it 'lights the left bar of the diagram once a step is taken back to the first' do
    find('[data-match-steps-target="next"]').click
    find('[data-match-steps-target="first"]').click

    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A1 / \d+\z})
    expect(page).to have_css('.step-halo.step-try:not(.step-halo-hidden)')
  end

  it 'shows the frame when the replay is played' do
    find('[data-match-steps-target="play"]').click

    expect(page).to have_css('.step-halo:not(.step-halo-hidden)')
    find('[data-match-steps-target="play"]').click
  end

  it 'shows the frame when the first move is made with an arrow key' do
    # send_keys focuses the button without clicking it, so nothing has been used before the key.
    find('[data-match-steps-target="play"]').send_keys(:right)

    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A2 / \d+\z})
    expect(page).to have_css('.step-halo:not(.step-halo-hidden)')
  end

  it 'leaves the diagram bare again when the pattern changes' do
    find('[data-match-steps-target="next"]').click
    expect(page).to have_css('.step-halo:not(.step-halo-hidden)')

    fill_in 'regular_expression[regular_expression]', with: '(a|ab)d'

    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A1 / \d+\z})
    expect(page).to have_no_css('.step-halo:not(.step-halo-hidden)')
  end

  it 'offers the playback speeds in a select that starts at 1×' do
    select = find('select[data-match-steps-target="speed"]')

    expect(select.all('option').map(&:text)).to eq(%w[0.5× 1× 2× 4×])
    expect(select.value).to eq('1')
  end

  it 'plays faster when a faster speed is selected, and keeps the arrow keys for the select' do
    find('select[data-match-steps-target="speed"]').select('4×')
    find('[data-match-steps-target="speed"]').send_keys(:right)

    # The arrow key belongs to the select: it must not have moved the replay.
    expect(steps_counter).to start_with('1 /')

    find('[data-match-steps-target="play"]').click
    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A(?!1 /)})
    # The frame glides for 80% of the step, so the step time is what the select chose.
    ms = page.evaluate_script("parseInt(document.querySelector('[data-controller~=\"match-steps\"]').style.getPropertyValue('--step-ms'))")
    find('[data-match-steps-target="play"]').click
    expect(ms).to be < 100
  end

  it 'moves a step at a time and marks the part of the pattern that takes it' do
    find('[data-match-steps-target="next"]').click
    find('[data-match-steps-target="next"]').click

    expect(steps_counter).to start_with('3 /')
    expect(page).to have_css('.step-halo.step-ok:not(.step-halo-hidden)')
    expect(page).to have_css('[data-match-steps-target="pattern"] .step-at', text: 'a')
  end

  it 'shows the attempt going back and trying the other branch' do
    find('[data-match-steps-target="last"]').click

    expect(page).to have_css('[data-match-steps-target="summary"]', text: /Attempts: 2 · Backtracks: [1-9]/)
    expect(page).to have_css('[data-match-steps-target="string"] .step-taken', count: 3)
  end

  it 'frames where the match goes back to while a step gives up a choice' do
    5.times { find('[data-match-steps-target="next"]').click }

    expect(page).to have_css('.step-halo.step-back .step-halo-tag', text: 'Back')
    expect(page).to have_css('.step-goal:not(.step-arrow-hidden)')
  end

  it 'does not point an arrow at the end of the replay when the last attempt gives up' do
    fill_in 'regular_expression[regular_expression]', with: '\d+/'
    fill_in 'regular_expression[test_string]', with: '1/ 2'
    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A1 / \d+\z})
    # The last trace step is the attempt giving up; the Done step after it is not somewhere to go back to.
    find('[data-match-steps-target="last"]').click
    find('[data-match-steps-target="previous"]').click

    expect(page).to have_css('.step-halo.step-back .step-halo-tag', text: 'Back')
    expect(page).to have_no_css('.step-goal:not(.step-arrow-hidden)')
  end

  it 'tints a repeated box as well as a plain one once the attempt has taken a character with it' do
    fill_in 'regular_expression[regular_expression]', with: '\d{1,2}/\d'
    fill_in 'regular_expression[test_string]', with: '12/3'
    expect(page).to have_css('[data-match-steps-target="counter"]', text: %r{\A1 / \d+\z})
    find('[data-match-steps-target="last"]').click
    # The engine tries the end of the string once more after the match, which clears the way through.
    previous = find('[data-match-steps-target="previous"]')
    5.times { previous.click unless page.has_css?('.step-halo-tag', text: '✓ Match', wait: 0) }

    fills = <<~JS
      [...document.querySelectorAll('svg.railroad-diagram g.step-passed rect:not(.group-box)')]
        .map((rect) => getComputedStyle(rect).fill)
    JS
    # The fill eases in over 0.2 s.
    tinted = nil
    30.times do
      tinted = page.evaluate_script(fills)
      break if tinted.size == 3 && tinted.uniq == ['rgb(134, 239, 172)']

      sleep 0.1
    end

    expect(tinted).to eq(['rgb(134, 239, 172)'] * 3)
  end

  it 'ends with a step that says the search is over, and lights the right bar' do
    find('[data-match-steps-target="last"]').click

    expect(page).to have_css('.step-halo.step-ok .step-halo-tag', text: '✓ Done')
    expect(page).to have_css('[data-match-steps-target="status"]', text: '1 found', visible: :all)
    expect(page).to have_css('.step-halo.step-ok:not(.step-halo-hidden)')
  end

  it 'says where each match ends, then marks every match together at the end' do
    fill_in 'regular_expression[regular_expression]', with: '\d+'
    fill_in 'regular_expression[test_string]', with: 'a1 b22 c333'
    find('[data-match-steps-target="last"]').click

    expect(page).to have_css('.step-halo-tag', text: '✓ Done')
    expect(page).to have_css('[data-match-steps-target="status"]', text: '3 found', visible: :all)
    # Every match is one range, rounded at its two ends only: 1, 22 and 333 are three ranges.
    expect(page).to have_css('.step-char.step-taken', count: 6)
    expect(page).to have_css('.step-char.step-taken-start', count: 3)

    # Behind the last match the engine still tries the rest of the string, so Match 3 is a few steps back.
    previous = find('[data-match-steps-target="previous"]')
    10.times { previous.click unless page.has_css?('.step-halo-tag', text: '✓ Match 3', wait: 0) }

    expect(page).to have_css('.step-halo-tag', text: '✓ Match 3')
    expect(page).to have_css('[data-match-steps-target="status"]', text: 'at 8–11', visible: :all)
    expect(page).to have_css('.step-char.step-found', count: 3)
    # The ones found before are ranges too: 1 and 22 are two ranges.
    expect(page).to have_css('.step-char.step-found.step-taken-start', count: 2)
    expect(page).to have_css('.step-char.step-found.step-taken-end', count: 2)
  end

  it 'ends with a step that says nothing matched' do
    fill_in 'regular_expression[regular_expression]', with: 'zzz'
    find('[data-match-steps-target="last"]').click

    expect(page).to have_css('.step-halo.step-fail .step-halo-tag', text: '✗ No match')
  end

  it 'moves with the arrow keys while a step button has focus' do
    find('[data-match-steps-target="next"]').click
    find('[data-match-steps-target="next"]').send_keys(:right)

    expect(steps_counter).to start_with('3 /')
    find('[data-match-steps-target="next"]').send_keys(:left)

    expect(steps_counter).to start_with('2 /')
  end

  it 'says why there are no steps for a pattern it cannot trace' do
    fill_in 'regular_expression[regular_expression]', with: '(?<!x)abc'

    expect(page).to have_text('Steps are not shown for this pattern yet (lookbehind).')
    expect(page).to have_no_css('[data-match-steps-target="counter"]')
  end

  it 'keeps the diagram box the same size from step to step' do
    # The frame, its tag and the arrows are drawn over the diagram. When they were left to widen what
    # the box scrolls, a scrollbar came and went from step to step and the page below moved.
    size = <<~JS
      (() => {
        const box = document.querySelector('[data-match-steps-target="diagram"]');
        return [box.getBoundingClientRect().height, box.scrollWidth, box.scrollHeight].join(' ');
      })()
    JS
    expect(page).to have_css('[data-match-steps-target="counter"]', text: '1 / 20')
    sizes = [page.evaluate_script(size)]
    10.times do
      find('[data-match-steps-target="next"]').click
      sizes << page.evaluate_script(size)
    end

    expect(sizes.uniq.size).to eq(1)
  end

  it 'leaves the lit box out of the enlarged diagram' do
    find('[data-match-steps-target="next"]').click
    find('button[data-action="click->diagram-modal#open"]').click

    expect(page).to have_css('[data-diagram-modal-target="content"] svg')
    expect(page).to have_no_css('[data-diagram-modal-target="content"] .step-layer')
  end
end

require 'rails_helper'

RSpec.feature "Kanban board", type: :system do
  let(:user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let(:ticket) { project.tickets.first }
  let(:statuses) { project.ticket_metadata.find_by!(kind: "status").options.to_a }

  before do
    user.confirm
    sign_in user
  end

  def column(status)
    find("[data-option-id='#{status.id}']")
  end

  def drag(card, list)
    page.driver.browser.action.click_and_hold(card.native).move_by(0, 10)
        .move_to(list.native).move_by(5, 5).release.perform
  end

  scenario "move a ticket by dragging, then with the select box", js: true do
    todo, doing, done = statuses
    visit project_path(project)
    click_link I18n.t("board.title")

    drag(column(todo).find("#board-ticket-#{ticket.id}"), column(done))
    expect(page).to have_content I18n.t("board.flash.moved", ticket: ticket.title, status: done.name)
    expect(column(done)).to have_css("#board-ticket-#{ticket.id}")
    expect(Ticket.find(ticket.id).status_option).to eq(done)

    column(done).find("select").select(doing.name)
    expect(page).to have_content I18n.t("board.flash.moved", ticket: ticket.title, status: doing.name)
    visit current_path
    expect(column(doing)).to have_css("#board-ticket-#{ticket.id}")
  end

  scenario "put the card back when the move is rejected", js: true do
    todo, _doing, done = statuses
    visit project_board_path(project)
    done.destroy!

    drag(column(todo).find("#board-ticket-#{ticket.id}"), column(done))
    expect(page).to have_content I18n.t("board.flash.status_not_found")
    expect(column(todo)).to have_css("#board-ticket-#{ticket.id}")
  end
end

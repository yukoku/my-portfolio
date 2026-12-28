module TicketsHelper
  # 完了したチケットのタイトルには取り消し線を付ける
  def ticket_title_class(ticket)
    "ticket-title-closed" if ticket.closed?
  end
end

# チケットの担当になった人へのメール通知
module AssigneeNotification
  private

  def notify_assignee(ticket)
    assignee = ticket.assignee
    return unless ticket.notifiable?(assignee, actor: current_user)

    TicketMailer.with(recipient: assignee, actor: current_user, ticket: ticket).assigned_email.deliver_later
  end
end

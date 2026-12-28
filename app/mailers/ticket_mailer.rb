class TicketMailer < ApplicationMailer
  def assigned_email
    @recipient = params[:recipient]
    @actor = params[:actor]
    @ticket = params[:ticket]
    @project = @ticket.project
    mail(to: @recipient.email,
         subject: I18n.t("ticket.mail.assigned.subject", project: @project.name, ticket: @ticket.title))
  end

  def commented_email
    @recipient = params[:recipient]
    @comment = params[:comment]
    @ticket = @comment.ticket
    @project = @ticket.project
    mail(to: @recipient.email,
         subject: I18n.t("ticket.mail.commented.subject", project: @project.name, ticket: @ticket.title))
  end
end

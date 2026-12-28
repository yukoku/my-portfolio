crumb :root do
  link "Home", root_path
end

crumb :dashboard do
  link "Dashboard", dashboard_path
end

crumb :ticket_search do
  link "Search", ticket_search_path
end

crumb :users do
  link "Users", users_path
end

crumb :projects do
  link "Projects", projects_path
end

crumb :user_invitation do
  link "Invitation", new_user_invitation_path
end

crumb :user do |user|
  link user.name || "New user", user
  parent :users
end

crumb :project do |project|
  link project.name || "New project", project
  parent :projects
end

crumb :project_board do |project|
  link "Board", project_board_path(project)
  parent :project, project
end

crumb :project_ticket do |project, ticket|
  # 編集エラー時に入力中の（空の）タイトルではなく保存済みのタイトルを表示する
  link ticket.title_was || "New ticket", project_ticket_path(project, ticket)
  parent :project, project
end

crumb :ticket_drafts do |project|
  link I18n.t("ticket_draft.title"), new_project_ticket_draft_path(project)
  parent :project, project
end

crumb :ticket_metadata_options do |project|
  link I18n.t("ticket_metadata_option.title.index"), project_ticket_metadata_options_path(project)
  parent :project, project
end

crumb :project_member do |project|
  link "Invitation", new_project_member_path
  parent :project, project
end

crumb :user_tickets do |user|
   link "Tickets", tickets_path(user.id)
   parent :user, user
end

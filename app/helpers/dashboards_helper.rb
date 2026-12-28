module DashboardsHelper
  def due_distance_label(due_on, today: Time.zone.today)
    days = (due_on - today).to_i
    return t("dashboard.due.today") if days.zero?

    days.negative? ? t("dashboard.due.overdue", count: -days) : t("dashboard.due.remaining", count: days)
  end
end

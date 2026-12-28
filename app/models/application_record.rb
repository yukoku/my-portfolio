class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true

  # 期限なしを先頭にし、期限が同じ場合も順番が変わらないように id で並べる
  scope :order_by_due_on, -> { order(arel_table[:due_on].asc.nulls_first, :id) }
end

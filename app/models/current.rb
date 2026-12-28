# リクエストの間だけ有効な値。変更履歴に「誰が」を残すために使う
class Current < ActiveSupport::CurrentAttributes
  attribute :user
end

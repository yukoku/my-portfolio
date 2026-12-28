# メモや議事録から、これから行う作業を AI に取り出させて、チケットの下書き（Hash の配列）にする。
# 担当者や優先度はプロジェクトにあるものだけを候補として渡し、名前で選ばせてから id に直す。
class TicketDraftWriter
  MAX_DRAFTS = 15
  WEEKDAYS = %w[月 火 水 木 金 土 日].freeze

  def initialize(project, memo, today: Time.zone.today)
    @project = project
    @memo = memo
    @today = today
  end

  def drafts
    result = LocalLlm.instance.generate_json(system: instructions, prompt: "メモ:\n#{@memo}", schema: schema)
    return [] unless result["has_work"]

    Array(result["tickets"]).select { |item| item["title"].present? }.map { |item| draft_from(item) }
  end

  private

  def draft_from(item)
    {
      "title" => item["title"].strip.first(255),
      "description" => item["description"].to_s.strip,
      "assignee_id" => members[item["assignee"]],
      "attribute_option_id" => options("attribute")[item["attribute"]],
      "priority_option_id" => options("priority")[item["priority"]],
      "due_on" => due_on_from(item["due_on"]),
      "deadline_words" => item["deadline_words"].presence
    }
  end

  # 過ぎた日付は期日に設定できないので、確認する人に選んでもらう
  def due_on_from(value)
    date = Date.iso8601(value.to_s)
    date.iso8601 if date >= @today
  rescue Date::Error
    nil
  end

  def members
    @members ||= @project.accepted_users.pluck(:name, :id).to_h
  end

  def options(kind)
    @options ||= {}
    @options[kind] ||= @project.metadata_options(kind).pluck(:name, :id).to_h
  end

  def schema
    ticket = {
      title: { type: "string" },
      description: { type: "string" },
      assignee: choice(members.keys),
      attribute: choice(options("attribute").keys),
      priority: choice(options("priority").keys),
      deadline_words: nullable(type: "string"),
      due_on: nullable(type: "string", format: "date")
    }
    object(has_work: { type: "boolean" },
           tickets: { type: "array", maxItems: MAX_DRAFTS, items: object(ticket) })
  end

  def object(properties)
    { type: "object", properties: properties, required: properties.keys }
  end

  def choice(names)
    names.empty? ? { type: "null" } : nullable(type: "string", enum: names)
  end

  def nullable(type)
    { anyOf: [type, { type: "null" }] }
  end

  # 小さいモデルは日付の計算を間違えやすいので、日付の一覧を渡して選ばせる
  def instructions
    <<~TEXT
      あなたはプロジェクト管理の補助をします。渡されたメモから、これから行う作業だけを取り出し、チケットの下書きを作ります。
      - 1つの作業につき1件。感想、雑談、次回の会議の日時、終わった作業は含めない。
      - has_work: メモに、誰かがこれから行う作業があれば true。日記や感想、報告だけなら false にして、tickets は空の配列にする。
      - title: 何をするかが分かる短い文（30文字以内）。
      - description: メモに書かれている背景や条件を1〜3文で書く。メモにないことは書かない。
      - attribute: 作業の種別。不具合の修正、新しい機能や改善、環境の用意、文書の作成など、作業の性質に合うものを候補から選ぶ。どれにも合わなければ null。
      - priority: 「至急」「急ぎ」などの言葉があるときだけ選び、なければ null。
      - assignee: メモで担当に決まっている人だけ。候補: #{members.keys.join('、')}。未定なら null。
      - deadline_words: 期限を表す言葉をメモからそのまま抜き出す。なければ null。
      - due_on: deadline_words が表す日付。下の日付の一覧を見て決める。なければ null。

      今日: #{@today.iso8601}（#{WEEKDAYS[@today.cwday - 1]}曜）
      明日: #{(@today + 1).iso8601}
      明後日: #{(@today + 2).iso8601}
      #{weeks}
    TEXT
  end

  def weeks
    %w[今週 来週 再来週].each_with_index.map do |name, week|
      monday = @today.beginning_of_week(:monday) + week.weeks
      days = WEEKDAYS.each_with_index.map { |day, i| "#{day}曜=#{(monday + i).iso8601}" }
      "#{name}: #{days.join(', ')}"
    end.join("\n")
  end
end

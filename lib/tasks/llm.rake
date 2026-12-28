namespace :llm do
  desc "チケットの下書きを作る AI のモデル（約 4GB）をダウンロードする"
  task pull: :environment do
    puts "#{LocalLlm::MODEL} をダウンロードしています。数分から数十分かかります..."
    LocalLlm.instance.pull
    puts "準備ができました。"
  end
end

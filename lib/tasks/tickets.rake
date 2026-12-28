namespace :tickets do
  desc "意味の検索に使うベクトルがない、または古いチケットの分を作る"
  task embed: :environment do
    puts "#{Ticket.embed_outdated} 件のチケットのベクトルを作りました"
  end
end

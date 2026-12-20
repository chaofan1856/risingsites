namespace :articles do
  desc "Create the articles in db/articles/ that are not in the database yet"
  task import: :environment do
    ArticleImport.run
  end
end

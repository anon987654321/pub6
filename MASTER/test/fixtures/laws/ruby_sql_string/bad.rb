User.where("name = '#{name}'")
Post.exists?("title = '#{title}'")

User.where("name = '#{name}'")
Post.exists?("title = '#{title}'")
Post.update_all("views = views + #{n}")
Item.delete_all("legacy = '#{flag}'")

User.where(name: name)
Post.update_all(published: true)
Item.delete_all
assert I18n.exists?("origins.#{item.origin}", :nb)

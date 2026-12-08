system("tar xf #{archive}")
eval(params[:code])
files = `ls #{dir}`
puts(`cat #{path}`)
`rm #{tmp}`
ids = [`id #{user}`]

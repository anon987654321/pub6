system("tar xf #{archive}")
eval(params[:code])
files = `ls #{dir}`
puts(`cat #{path}`)
`rm #{tmp}`
ids = [`id #{user}`]
Open3.capture2("ls #{dir}")
IO.popen("cat #{path}")

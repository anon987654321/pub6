system("tar xf #{archive}")
eval(params[:code])
files = `ls #{dir}`

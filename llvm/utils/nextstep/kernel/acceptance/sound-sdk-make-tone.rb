path,value=ARGV
sample=Integer(value)
frames=5512
File.binwrite(path,[0x2e736e64,28,frames*4,3,22050,2,"265\0"].pack('N6a4')+([sample,sample]*frames).pack('s>*'))

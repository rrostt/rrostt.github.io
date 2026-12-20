require "digest"
require "open3"

html = File.read("_site/cv/index.html")
pdf = "_site/assets/Mattias-Rost-CV.pdf"
version = Digest::SHA256.file(pdf).hexdigest[0, 12]
abort "CV download does not match PDF" unless html.include?("/assets/Mattias-Rost-CV.pdf?v=#{version}")
abort "Missing CV navigation" unless File.read("_site/index.html").include?('href="/cv/"')
abort "Unexpected source file in Pages output" if File.exist?("_site/cv-source.md")
abort "Incomplete CV page" unless html.scan(/<section id=/).size == 12 && html.include?('id="press-and-media"')
text, status = Open3.capture2("pdftotext", pdf, "-")
abort "PDF extraction failed" unless status.success?
text = text.gsub(/\s+/, " ")
["Academic qualifications", "Press and media", "Journal and magazine articles",
 "Conference papers", "Doctoral thesis"].each do |heading|
  abort "Missing PDF section: #{heading}" unless text.include?(heading)
end
puts "CV page, PDF and bibliography verified"

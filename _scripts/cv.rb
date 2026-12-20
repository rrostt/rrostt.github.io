# Run ruby _scripts/cv.rb before Jekyll, or pass a local CV README as an argument.
require "json"
require "open3"
require "tmpdir"
require "digest"
require "fileutils"

if ARGV.empty?
  source, status = Open3.capture2("gh", "api", "repos/rrostt/cv/contents/README.md?ref=main",
                                 "-H", "Accept: application/vnd.github.raw+json")
  abort "Could not read rrostt/cv. Alternatively, pass a local README.md path." unless status.success?
else
  source = File.read(ARGV.fetch(0))
end

# Only import the sections selected for the website.
# Keep year-only dates from becoming numbered lists in Kramdown.
source = source.gsub(/^- (\d{4})\. /) { "- #{$1}\\. " }
intro, *parts = source.split(/^## /)
sections = parts.to_h do |part|
  title, body = part.split("\n", 2)
  [title.strip, body.strip]
end
timeline = ["Academic qualifications", "Employment"].to_h do |title|
  rows = sections.fetch(title).lines.reject { |line| line.strip.empty? }.map do |line|
    match = line.strip.match(/\A- \*\*(.+?) — (.+?)\*\*, (.+)\z/)
    abort "Unexpected entry format in #{title}" unless match
    match.captures
  end
  [title, rows]
end
def subsections(body)
  body.split(/^### /).drop(1).to_h do |part|
    title, content = part.split("\n", 2)
    [title.strip, content.strip]
  end
end

media = subsections(sections.fetch("Press, media and public engagement"))
sections["Doctoral supervision"] = subsections(sections.fetch("Student supervision")).fetch("Doctoral supervision")
sections["Press and media"] = ["Interviews and expert commentary", "Research coverage and institutional media"].map do |title|
  "### #{title}\n\n#{media.fetch(title)}"
end.join("\n\n")
sections["Podcast"] = media.fetch("Podcast")

more = [
  "Academic leadership and institutional service",
  "Research funding and commissioned projects",
  "Teaching and course development",
  "Doctoral supervision",
  "Awards and recognition",
  "Academic service",
  "Invited talks and public lectures",
  "Opinion articles and public writing",
  "Press and media",
  "Podcast"
].to_h { |title| [title, sections.fetch(title)] }

data = {
  layout: "cv", nav_order: 4, title: "CV", permalink: "/cv/",
  description: "Mattias Rost’s academic appointments, research funding, teaching, supervision, awards and media appearances.",
  updated: intro[/^Last updated: (\d{4}-\d{2}-\d{2})/, 1],
  profile: sections.fetch("Research profile").split(/\n\s*\n/).first,
  timeline: timeline, more: more
}
File.write(File.expand_path("../_pages/cv.html", __dir__), "---\n#{JSON.pretty_generate(data)}\n---\n")

# Print the rendered CV alone, without the site's header, analytics or navigation.
Dir.chdir(File.expand_path("..", __dir__)) do
  Dir.mktmpdir("cv-print") do |dir|
    build = File.join(dir, "site")
    system("bundle", "exec", "jekyll", "build", "--destination", build, exception: true)
    article = File.read(File.join(build, "cv/index.html"))[/<article class="cv".*?<\/article>/m]
    abort "CV article missing from Jekyll build" unless article
    # Render the bibliography only in the PDF, keeping the web list on /publications/.
    publications = sections.fetch("Publications")
    bibliography, status = Open3.capture2("bundle", "exec", "ruby", "-e",
      'require "kramdown"; print Kramdown::Document.new(STDIN.read).to_html', stdin_data: publications)
    count = publications.scan(/^- /).size
    abort "Incomplete publications list" unless status.success? && count.positive? && bibliography.scan("<li>").size == count
    article.sub!("</article>") do
      %(<section id="publications"><h2>Publications</h2>#{bibliography}</section></article>)
    end
    html = File.join(dir, "cv.html")
    File.write(html, <<~HTML)
      <!doctype html><html lang="en"><meta charset="utf-8">
      <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
      <base href="https://rost.me/">
      <title>Mattias Rost — Curriculum vitae</title>
      <style>#{File.read("css/style.css")}#{File.read("_scripts/cv-print.css")}</style>
      <body>#{article}</body></html>
    HTML
    chrome = ENV.fetch("CHROME_BIN", RUBY_PLATFORM.include?("darwin") ?
      "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" : "google-chrome")
    pdf = File.join(dir, "cv.pdf")
    system(chrome, "--headless", "--no-pdf-header-footer", "--disable-background-networking",
           "--user-data-dir=#{dir}/profile", "--print-to-pdf=#{pdf}", "file://#{html}", exception: true)
    FileUtils.cp(pdf, "assets/Mattias-Rost-CV.pdf")
    data[:pdf_version] = Digest::SHA256.file(pdf).hexdigest[0, 12]
    File.write("_pages/cv.html", "---\n#{JSON.pretty_generate(data)}\n---\n")
    puts "CV PDF generated with #{count} publications"
  end
end

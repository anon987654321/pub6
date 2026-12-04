# frozen_string_literal: true

desc "Run the test suite"
task :test do
  Dir[File.join(__dir__, "test", "test_*.rb")].sort.each { |file| require file }
end

desc "Apply MASTER's detectors to the constitutional core"
task :dogfood do
  sh "ruby", File.join(__dir__, "bin", "master"), "check",
     "constitution.yml", "AGENTS.md", "CORE.md", "DESIGN.md", "README.md",
     "lib", "bin", "test", "Rakefile"
end

task default: %i[dogfood test]

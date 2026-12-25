# frozen_string_literal: true

require_relative "helper"

class TestLaws < Minitest::Test
  def test_every_detector_catches_its_bad_fixture_and_passes_its_good_one
    Master::Law.all.each do |law|
      bad, good = law.fixtures
      refute_nil bad, "#{law.id} has no bad fixture"
      refute_nil good, "#{law.id} has no good fixture"
      refute_empty law.check(bad, File.read(bad, encoding: "UTF-8")), "#{law.id} misses #{bad}"
      assert_empty law.check(good, File.read(good, encoding: "UTF-8")), "#{law.id} flags #{good}"
    end
  end

  def test_applies_matches_the_basename_glob_or_a_declared_shebang
    law = Master::Law.new("applies_probe", "UNSAFE_CALLS", ["*.rb"], nil, ->(_text) { [] })
    assert law.applies?("deep/dir/note.rb", "x = 1\n"), "a basename glob ignores directories"
    refute law.applies?("note.js", "x = 1\n"), "a foreign extension stays out of scope"
    refute law.applies?("bin/run", "#!/usr/bin/env ruby\n"), "no declared shebang means no extensionless match"

    scripted = Master::Law.new("shebang_probe", "UNSAFE_CALLS", [], /\A#!.*\bruby\b/, ->(_text) { [] })
    assert scripted.applies?("bin/run", "#!/usr/bin/env ruby\nputs 1\n"), "a declared shebang admits the script"
    refute scripted.applies?("bin/run", "#!/bin/sh\nputs 1\n"), "a foreign shebang stays out of scope"
    refute scripted.applies?("bin/run", "puts 1\n"), "a file without a shebang stays out of scope"
  end

  def test_every_detector_names_a_principle_the_constitution_owns
    names = Master::Constitution.load.principle_names
    Master::Law.all.each do |law|
      assert_includes names, law.principle, "#{law.id} names unknown principle #{law.principle}"
    end
  end

  def test_silent_rescue_recognizes_code_not_quoted_examples
    law = Master::Law::REGISTRY.fetch("ruby_silent_rescue")
    ["value = (compute rescue nil)\n", "items.each { |item| process(item) rescue next }\n",
     "compute rescue nil # ignored\n", "begin; compute; rescue; end", "begin\n  compute\nrescue StandardError\n  # ignored\nend\n"].each do |source|
      refute_empty law.check("x.rb", source), source
    end
    ["# compute rescue nil\n", %q(puts "compute rescue nil"), "compute rescue nil || warn('error')\n",
     "begin; compute; rescue StandardError; warn(\"error\"); end",
     "begin\n  compute\nrescue StandardError => error\n  warn(error.message)\nend\n"].each do |source|
      assert_empty law.check("x.rb", source), source
    end
  end

  def test_secret_detection_reads_prefixed_names_and_bare_values_but_not_references
    law = Master::Law::REGISTRY.fetch("secret_in_source")
    [ %(client_secret = "8f2a9c1de4b74f0aa1b2c3d4e5f60718"\n),
      %(AWS_SECRET_ACCESS_KEY = "wJalrXUtnFEMIK7MDENGbPxRfiCYEXAMPLEKEY"\n),
      "database:\n  password: hunter2hunter2\n",
      "export DB_PASSWORD=hunter2hunter2\n",
      %(api_key: 'abcd1234efgh5678'\n),
      "refresh_token: 9f8e7d6c5b4a3210\n" ].each do |source|
      refute_empty law.check("x.yml", source), source
    end
    [ %(password: <%= ENV.fetch("DB_PASSWORD") %>\n),
      "password: params[:password]\n",
      "api_key: Rails.application.credentials.api_key\n",
      "token: cookies.signed[:token]\n",
      %(password: "<%= @user.password %>"\n),
      "secret_key_base: <%= ENV[\"SECRET_KEY_BASE\"] %>\n",
      "token_ttl: 30.minutes\n",
      "max_tokens: 4096\n" ].each do |source|
      assert_empty law.check("x.yml", source), source
    end
    assert_empty law.check("test/account_test.rb", %(password: "hunter2hunter2"\n))
  end

  def test_unsafe_call_reads_a_backtick_as_a_command_only_where_one_can_start
    law = Master::Law::REGISTRY.fetch("ruby_unsafe_call")
    bad, = law.fixtures
    File.readlines(bad).each { |line| refute_empty law.check("command.rb", line), line }
  end

  def test_every_listed_shell_sink_survives_the_candidate_guard
    law = Master::Law::REGISTRY.fetch("ruby_unsafe_call")

    Master::SHELL_SINKS.each do |sink|
      source = %(#{sink}("ls \#{dir}")\n)
      refute_empty law.check("command.rb", source), "#{sink} must reach the token walk"
    end
  end

  def test_unsafe_call_reads_eval_only_as_a_bare_call
    law = Master::Law::REGISTRY.fetch("ruby_unsafe_call")

    assert_equal [1], law.check("a.rb", %(eval(user_input)\n)).map(&:line)
    assert_equal [1], law.check("a.rb", %(Kernel.eval(user_input)\n)).map(&:line)
    assert_empty law.check("a.rb", %(handlers[:eval] = :eval\n)), "a symbol is not a call"
    assert_empty law.check("a.rb", %(document.eval("1 + 1")\n)), "a receiver method is not Kernel#eval"
    assert_empty law.check("a.rb", %(document&.eval("1 + 1")\n)), "a safe-navigation receiver method is not Kernel#eval"
  end

  def test_a_query_bound_to_one_person_is_not_a_tenant_wide_read
    law = Master::Law::REGISTRY.fetch("rails_tenant_scoping")

    assert_empty law.check("RAILS/app/jobs/purge.rb", "Item.where(user_id: user.id).each { |item| item.destroy }\n"),
                 "an erasure job keys on the user's own id"
    assert_empty law.check("RAILS/app/jobs/inbox.rb", "Message.where(sender_id: user.id).find_each { |m| m.touch }\n"),
                 "a sender-keyed read crosses no tenant"
    assert_empty law.check("RAILS/app/jobs/billing.rb", "BillingSubscription.where(account_id: account.id).find_each { }\n"),
                 "an account key bounds the read"
    assert_empty law.check("RAILS/app/models/charge.rb", "Charge.where(user: Current.user).each { |c| c.touch }\n"),
                 "a user association bounds the read"
    refute_empty law.check("RAILS/app/models/report.rb", "Item.where(category_id: 3).each { |item| item.touch }\n"),
                 "a category key does not bound the read to one person"
  end

  def test_tenant_scoping_reads_the_whole_chain_and_skips_literal_text
    law = Master::Law::REGISTRY.fetch("rails_tenant_scoping")

    assert_empty law.check("RAILS/app/controllers/items_controller.rb",
                           "Item.where(published: true)\n  .in_current_city.each { |item| item.touch }\n"),
                 "a scope on the next line binds the query"
    assert_empty law.check("RAILS/app/controllers/sessions_controller.rb",
                           "User.where(deleted_at: nil)\n    .find_by(email_verification_token: token)\n"),
                 "a chained find_by resolves to one row"
    assert_empty law.check("RAILS/app/controllers/pwa_controller.rb",
                           "JS = <<~JS\n  Promise.all([a])\nJS\n"),
                 "a JavaScript heredoc is not Ruby"
    refute_empty law.check("RAILS/app/models/item.rb", "Item.where(published: true).each { |item| item.touch }\n")
  end

  def test_erb_copy_survives_interpolation_and_keeps_the_copy
    law = Master::Law::REGISTRY.fetch("norwegian_em_dash")
    path = "RAILS/amber/app/views/items/_row.html.erb"

    assert_empty law.check(path, "<%= tag.li do %>Hei<%= end %>\n"),
                 "an interpolated template is code plus copy"
    refute_empty law.check(path, "<p>Hei — der</p>\n"), "an em dash in copy still fires"
    assert_empty law.check(path, "<%# Hei — kommentar %>\n"), "a comment is not copy"
  end

  def test_tenant_scoping_governs_rails_code_and_leaves_master_tooling_alone
    law = Master::Law::REGISTRY.fetch("rails_tenant_scoping")
    query = "Leads.where(status: params[:status]).each { |lead| lead.touch }\n"
    scoped_query = "Leads.where(city_id: params[:city_id]).each { |lead| lead.touch }\n"
    enumeration = "Account.all.each { |account| account.refresh! }\n"
    tooling = "accounts.all.each { |account| account.refresh! }\n"

    assert_equal [1], law.check("RAILS/app/models/lead.rb", query).map(&:line)
    assert_equal [1], law.check("RAILS/app/models/account.rb", enumeration).map(&:line)
    assert_empty law.check("RAILS/app/models/account.rb", "Account.in_current_city.each { |a| a.refresh! }\n")
    assert_empty law.check("RAILS/app/models/lead.rb", scoped_query), "a city constraint satisfies the law"
    assert_empty law.check("MASTER/lib/master/cli.rb", enumeration), "MASTER tooling holds no ActiveRecord relation"
    assert_empty law.check("MASTER/lib/master/home.rb", tooling)
    assert_empty law.check("RAILS/test/models/account_test.rb", enumeration), "tests are out of scope"
    assert_empty law.check("RAILS/brgen/test/models/account_test.rb", enumeration), "a nested app test is out of scope too"
    assert_empty law.check("RAILS/db/schema.rb", enumeration), "schema history is out of scope"
    assert_empty law.check("RAILS/bsdports/app/models/port.rb", enumeration), "BSDPorts is not city-tenanted"
    assert_empty law.check("RAILS/amber/app/jobs/user_purge_job.rb", enumeration), "Amber wardrobe is not city-tenanted"
    assert_equal [1], law.check("RAILS/brgen/app/models/lead.rb", enumeration).map(&:line), "Brgen remains governed"
  end

  def test_html_structure_reads_markup_around_erb_tags
    alt = Master::Law::REGISTRY.fetch("html_img_alt")
    lang = Master::Law::REGISTRY.fetch("html_lang")
    assert_empty alt.check("a.html.erb", %(<img src="<%= photo.url %>" alt="<%= photo.caption %>">\n))
    assert_equal [2], alt.check("b.html.erb", %(<p>\n<img src="<%= photo.url %>">\n)).map(&:line)
    assert_empty lang.check("c.html.erb", %(<%# goes on\n    <html> because %>\n<html lang="<%= I18n.locale %>">\n))
    assert_equal [1], lang.check("d.html.erb", %(<html class="<%= theme %>">\n)).map(&:line)
  end

  def test_static_markup_skips_comments_dynamic_values_and_raw_text
    ids = Master::Law::REGISTRY.fetch("html_duplicate_id")
    classes = Master::Law::REGISTRY.fetch("markup_class_names")
    source = <<~HTML
      <!-- <p id="same" class="not-real"></p> -->
      <script>const markup = '<p id="same" class="not-real">';</script>
      <div data-id="same" data-class="not-real" id="same"></div>
      <p id="item_<%= item.id %>"></p>
      <p id="item_<%= other.id %>"></p>
      <aside
        id="same" class="feed-card"></aside>
    HTML
    assert_equal [6], ids.check("view.html.erb", source).map(&:line)
    assert_equal [6], classes.check("view.html.erb", source).map(&:line)
    assert_empty classes.check("vendor/view.html", source)
    assert_empty ids.check("public/view.html", source)
    assert_empty classes.check("view.html", '<p title=" class=not-real " class="feed_card">')
    assert_equal 1, ids.check("view.html", '<p id=one></p><p id=one></p>').size
  end

  def test_sql_string_flags_every_interpolated_query_but_not_translation_lookups
    law = Master::Law::REGISTRY.fetch("ruby_sql_string")
    bad, = law.fixtures
    File.readlines(bad).each { |line| refute_empty law.check("query.rb", line), line }
  end

  def test_js_debug_spares_programs_whose_stdout_is_their_interface
    law = Master::Law::REGISTRY.fetch("js_debug")
    log = "console.log(JSON.stringify({ printed }))\n"
    assert_empty law.check("RAILS/brgen/test/javascript/print_press.mjs", log)
    assert_empty law.check("RAILS/amber/__logo/generate.mjs", %(import { join } from "node:path";\n#{log}))
    assert_empty law.check("STUDIO/canon.cjs", %(const fs = require("node:fs");\n#{log}))
    refute_empty law.check("STUDIO/canon.mjs", %(const fs = require("node:fs");\ndebugger;\n))
    refute_empty law.check("RAILS/brgen/app/javascript/controllers/feed_controller.js", log)
  end

  def test_shared_test_examples_hold_test_credentials
    law = Master::Law::REGISTRY.fetch("secret_in_source")
    fixture = %(User.create!(password: "password123")\n)
    assert_empty law.check("RAILS/__shared/lib/shared/user_auth_examples.rb", fixture)
    refute_empty law.check("RAILS/amber/db/seeds.rb", fixture)
  end

  def test_important_is_spared_in_global_guarantees_comments_and_vendored_css
    law = Master::Law::REGISTRY.fetch("css_important")
    guarantee = "@media (prefers-reduced-motion: reduce) {\n  * { animation: none !important; }\n}\n" \
                "@media print {\n  .x { opacity: 1 !important; }\n}\n"
    assert_empty law.check("a/_animations.scss", guarantee)
    assert_empty law.check("a/_focus.scss", "/* no !important here\n * nor !important here */\n// or !important\n")
    %w[RAILS/amber/public/swiper-bundle.min.css RAILS/brgen/app/assets/builds/application.css].each do |path|
      assert_empty law.check(path, ".a { color: red !important; }\n"), path
    end
    assert_equal [4], law.check("b.scss", "#{guarantee.lines.first(3).join}.card { color: red !important; }\n").map(&:line)
  end

  def test_shell_strict_mode_is_read_past_the_header_comment
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    commented = "#!/bin/sh\n#{"# why\n" * 20}set -eu\ncd /tmp\n"
    assert_empty law.check("long_header.sh", commented)
    refute_empty law.check("late.sh", "#!/bin/sh\n#{"cd /tmp\n" * 15}set -eu\n")
  end

  def test_shell_strict_mode_spares_a_sourced_function_library
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    library = "#!/bin/ksh\n# why\nfirst() {\n  run\n}\n\nsecond() {\n  run\n}\n"
    assert_empty law.check("library.ksh", library)
    refute_empty law.check("library.ksh", "#{library}first\n")
    refute_empty law.check("library.ksh", library.sub("first()", "LIMIT=$(run)\nfirst()"))
    refute_empty law.check("library.ksh", "#!/bin/ksh\nfirst() {\n  run\n}; first\n")
  end

  def test_shell_strict_mode_spares_only_the_named_ruby_selector
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    path = "OPENBSD/lib/ruby_select.sh"
    source = File.read(File.join(Master::ROOT, "..", path))
    assert_empty law.check(path, source)
    refute_empty law.check("OPENBSD/lib/other.sh", source)
    refute_empty law.check(path, source.sub("sourced by sh, ksh and zsh", "executed"))
  end

  def test_native_rcd_contract_and_named_status_capture
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    native = "#!/bin/ksh\n. /etc/rc.d/rc.subr\nrc_cmd $1\n"
    assert_empty law.check("OPENBSD/mirror/etc/rc.d/brgen", native)
    refute_empty law.check("bin/brgen", native)
    refute_empty law.check("OPENBSD/mirror/etc/rc.d/brgen", "#!/bin/ksh\necho go\n")
    receipt = "#!/bin/sh\n# scan: intentional - STRICT_SHELL: report failure\n"
    body = "out=$(run)\nstatus=$?\nif [ \"$status\" -ne 0 ]; then\n  exit 1\nfi\n"
    assert_empty law.check("wrapper.sh", receipt + body)
    refute_empty law.check("wrapper.sh", receipt + "run\n")
    refute_empty law.check("wrapper.sh", receipt.sub("STRICT_SHELL", "CSS") + body)
  end

  def test_css_receipt_is_local_and_swiper_names_are_external
    css = Master::Law::REGISTRY.fetch("css_important")
    source = ".a { color: red !important; } // scan: intentional - css_important: override verified\n.b { color: blue !important; }\n"
    assert_equal [2], css.check("a.scss", source).map(&:line)
    refute_empty css.check("a.scss", source.sub("css_important", "STRICT_SHELL"))
    markup = Master::Law::REGISTRY.fetch("markup_class_names")
    assert_empty markup.check("view.html", '<div class="swiper-wrapper swiper-slide"></div>')
    assert_empty markup.check("view.html", '<div class="swiper-no-mousewheel"></div>')
    refute_empty markup.check("view.html", '<div class="swiper-custom"></div>')
  end

  def test_method_length_is_a_review_signal_not_a_comment_budget
    law = Master::Law::REGISTRY.fetch("ruby_long_method")
    short = "def short\n" + ("  # explanation\n\n" * 30) + "  1\nend\n"
    assert_empty law.check("short.rb", short)
    body = "  x = 1\n" * 25
    assert_empty law.check("boundary.rb", "def boundary\n#{body}end\n")
    findings = law.check("long.rb", "def long\n#{body}  x = 2\nend\n")
    assert_equal 1, findings.size
    assert_includes findings.first.message, "26 body lines"
    assert_includes findings.first.message, "review threshold"
  end

  def test_method_length_reads_signatures_that_span_lines
    law = Master::Law::REGISTRY.fetch("ruby_long_method")
    signature = "  def self.long(first,\n                second: nil, third: call(1))\n"
    findings = law.check("long.rb", "#{signature}#{"    x = 1\n" * 26}  end\n")
    assert_equal [1], findings.map(&:line)
    assert_includes findings.first.message, "26 body lines"
    assert_empty law.check("short.rb", "#{signature}#{"    x = 1\n" * 25}  end\n")
    endless = "  def pair(first,\n           second) = [first, second]\n"
    assert_empty law.check("endless.rb", "#{endless}#{"  attr_reader :x\n" * 40}end\n")
    # A single-line endless definition whose expression carries its own
    # balanced parens must not swallow the following methods either.
    oneline = "  def label(type) = I18n.t(type, scope: \"takeaway.cuisines\", default: type.to_s)\n"
    assert_empty law.check("endless_oneline.rb", "#{oneline}#{"  attr_reader :x\n" * 40}end\n")
    guarded = "def f(x = \"a) = b\")\n#{"  y = 1\n" * 26}end\n"
    assert_equal [1], law.check("default_arg.rb", guarded).map(&:line)
  end

  def test_migrations_are_history_not_load
    law = Master::Law::REGISTRY.fetch("ruby_long_method")
    long = "def change\n#{"  add_column :a, :b, :string\n" * 30}end\n"
    assert_empty law.check("RAILS/amber/db/migrate/20260101000000_create_things.rb", long)
    refute_empty law.check("RAILS/amber/app/models/thing.rb", long)
  end

  def test_named_credentials_are_test_data_in_tests_but_keys_are_secrets_everywhere
    law = Master::Law::REGISTRY.fetch("secret_in_source")
    named = %(user = User.new(password: "password123")\n)
    key = %(token = "ghp_#{'a' * 36}"\n)
    refute_empty law.check("app/models/user.rb", named)
    refute_empty law.check("db/seeds.rb", named)
    assert_empty law.check("RAILS/brgen/test/models/user_test.rb", named)
    assert_empty law.check("RAILS/brgen/config/locales/en.yml", %(  password: "Password1"\n))
    refute_empty law.check("RAILS/brgen/test/models/user_test.rb", key)
    refute_empty law.check("RAILS/brgen/config/locales/en.yml", key)
    refute_empty law.check("contest/app.rb", named)
    refute_empty law.check("RAILS/brgen/test/fixtures/users.yml", %(password: "hunter2hunter2"\n))
  end

  def test_file_length_alone_does_not_require_a_split
    refute Master::Law::REGISTRY.key?("long_file")
    path = File.join(Master::Law::FIXTURES, "long_file", "bad.rb")
    assert_operator File.foreach(path).count, :>, 300
    text = File.read(path, encoding: "UTF-8")
    assert_empty Master::Law.all.flat_map { |law| law.check(path, text) }
  end

  def test_shebang_scripts_without_extension_are_checked
    law = Master::Law::REGISTRY.fetch("shell_strict_mode")
    refute_empty law.check("bin/deploy", "#!/bin/zsh\necho go\n")
    assert_empty law.check("bin/deploy", "#!/bin/zsh\nsetopt err_exit\necho go\n")
  end

  def test_scope_keeps_missing_tracked_files_and_unmatched_requests
    Dir.mktmpdir do |dir|
      system("git", "-C", dir, "init", "-q", exception: true)
      File.write(File.join(dir, "gone.rb"), "x = 1\n")
      system("git", "-C", dir, "add", "gone.rb", exception: true)
      File.delete(File.join(dir, "gone.rb"))
      files = Master::Scan.files(dir, %w[gone.rb absent.rb])
      assert_equal %w[absent.rb gone.rb], files
      scan = Master::Scan.new(files, root: dir).run
      assert_equal files, scan.skipped.keys.sort
    end
  end

  def test_scan_does_not_read_a_symlink_outside_the_checkout
    Dir.mktmpdir do |dir|
      File.symlink(File.expand_path(__FILE__), File.join(dir, "outside.rb"))
      scan = Master::Scan.new(["outside.rb"], root: dir).run
      assert_equal({ "outside.rb" => "outside checkout" }, scan.skipped)
    end
  end

  def test_only_intentional_law_fixture_paths_are_excluded
    fixtures = %w[test/fixtures/laws/bad.rb MASTER/test/fixtures/laws/bad.rb]
    ordinary = %w[RAILS/test/fixtures/laws/bad.rb MASTER/test/fixtures/laws_extra/bad.rb]
    Dir.mktmpdir do |dir|
      (fixtures + ordinary).each do |path|
        full = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "x = 1\n")
      end
      scan = Master::Scan.new(fixtures + ordinary, root: dir).run
      assert_equal fixtures.to_h { |path| [path, Master::Scan::FIXTURE_REASON] }, scan.skipped
      assert_equal ordinary.sort, scan.detector_laws.keys.sort
    end
  end

  def test_scan_measures_binaries_at_binary_level_instead_of_skipping_them
    Dir.mktmpdir do |dir|
      File.binwrite(File.join(dir, "logo.png"), "\x89PNG\0\0")
      File.write(File.join(dir, "ok.rb"), "x = 1\n")
      scan = Master::Scan.new(%w[logo.png ok.rb], root: dir).run
      assert_empty scan.skipped
      assert_equal "png", scan.binaries.fetch("logo.png").fetch(:type)
      assert_empty scan.findings
    end
  end

  def test_norwegian_em_dash_reads_template_copy_not_template_comments
    law = Master::Law::REGISTRY.fetch("norwegian_em_dash")
    view = "RAILS/brgen/app/views/x/show.html.erb"
    {
      "<p>Byen — her</p>\n" => 1,
      %(<%= tag.h1 "\#{title} — \#{city}" %>\n) => 1,
      %(<%= f.select :x, opts, include_blank: '—' %>\n) => 1,
      "<%# Fleet row — brgen and amber %>\n" => 0,
      "<!-- layout — note -->\n" => 0,
      "<% total = 1 # sum — shown below %>\n" => 0,
      "<p>Byen – her</p>\n" => 0
    }.each do |source, count|
      assert_equal count, law.check(view, source).size, source
    end
    assert_equal [3], law.check(view, "<%# a\n—b %>\n<p>—</p>\n").map(&:line)
    assert_empty law.check("RAILS/master/app/views/face/index.html.erb", "<p>MASTER — face</p>\n")
  end

  def test_norwegian_em_dash_reads_seed_literals_not_ruby_comments
    law = Master::Law::REGISTRY.fetch("norwegian_em_dash")
    seed = "RAILS/brgen/lib/brgen/bergen_demo_data.rb"
    {
      %(title: "Brukt sykkel — Bergen sentrum"\n) => 1,
      %(  # the ancestor chain — BergenDemoSeeder still resolves\n) => 0,
      %(    %w[Torsk — vinter og sild]\n) => 1,
      %(title: "MacBook Pro 14\\" M3 — pent brukt"\n) => 1,
      %(latitude: 60.3963, name: "Fløyen — punkt"\n) => 1,
      %(bio = "Fløyen"\n) => 0,
      %(range = "Byparken–Nesttun"\n) => 0,
      # The corpus is read as a unit, no language is detected here: the
      # English pools are copy too and the sweep keeps them lawful with the
      # Norwegian ones.
      %(title: "Raining again — indoor things to do"\n) => 1
    }.each { |source, count| assert_equal count, law.check(seed, source).size, source }
    assert_equal [2], law.check(seed, "# note — åpent\n\"Byen — her\"\n").map(&:line)
    assert_equal [2], law.check(seed, "s = \"a\n— b\"\n").map(&:line)
    assert_empty law.check("RAILS/brgen/app/models/user.rb", "flash = \"Nå — kjør\"\n")
    assert_empty law.check("MASTER/lib/master/constitution.rb", "X = \"MASTER — face\"\n")
    assert_empty law.check("RAILS/brgen/lib/brgen/home_feed.rb", "# kept out — comment\n")
  end
end

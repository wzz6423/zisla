#!/usr/bin/env ruby
# frozen_string_literal: true

require 'minitest/autorun'
require 'yaml'
require 'json'
require 'open3'
require 'tmpdir'
require 'fileutils'
require_relative 'pr-metadata'

class AutomationWorkflowsTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)

  def setup
    @directory = Dir.mktmpdir('zisla-automation-workflows-')
    FileUtils.mkdir_p(File.join(@directory, 'bin'))
    FileUtils.mkdir_p(File.join(@directory, '.github'))
    FileUtils.mkdir_p(File.join(@directory, 'mac/Resources/Emoji'))
    File.write(File.join(@directory, '.github/project-automation.json'), JSON.generate(project: { owner: 'fixture-maintainer' }))
    File.write(File.join(@directory, 'mac/Resources/Emoji/EmojiNameAliases.json'), JSON.generate(emojiVersion: '17.0', cldrVersion: '48.0'))
    %w[gh git].each do |command|
      path = File.join(@directory, 'bin', command)
      File.write(path, <<~'SCRIPT')
        #!/usr/bin/env ruby
        require 'json'
        command = File.basename($PROGRAM_NAME)
        input = ARGV.include?('--input') ? STDIN.read : nil
        File.open(ENV.fetch('CAPTURE'), 'a') { |file| file.puts JSON.generate(command: command, args: ARGV, input: input) }
        if command == 'gh'
          exit ENV.fetch('API_EXIT', '0').to_i unless ENV.fetch('API_EXIT', '0') == '0'
          puts ENV.fetch('ASSIGNEE_COUNT', '0') if ARGV.first == 'api' && ARGV.include?('--jq')
        end
      SCRIPT
      File.chmod(0o755, path)
    end
  end

  def teardown
    FileUtils.remove_entry(@directory)
  end

  def test_emoji_creation_uses_an_event_triggering_token
    create = step('emoji-catalog-update', 'Create an update pull request')
    assert_equal '${{ secrets.PROJECT_AUTOMATION_TOKEN }}', create.fetch('env').fetch('GH_TOKEN')
    output, status = run_step(create, 'GH_TOKEN' => 'fixture-token')
    assert status.success?, output
    assert_equal 1, calls.count { |call| call['args'][0, 2] == %w[pr create] }
  end

  def test_emoji_creation_includes_a_valid_project_schedule_in_beijing_time
    date = File.join(@directory, 'bin/date')
    File.write(date, <<~'SCRIPT')
      #!/usr/bin/env ruby
      abort 'Schedule must use Beijing time' unless ENV['TZ'] == 'Asia/Shanghai'
      abort 'Schedule must use ISO dates' unless ARGV == ['+%F']
      puts '2026-10-04'
    SCRIPT
    File.chmod(0o755, date)
    output, status = run_step(step('emoji-catalog-update', 'Create an update pull request'), 'TZ' => 'UTC')
    assert status.success?, output
    body = File.read(File.join(@directory, 'emoji-catalog-pr.md'))
    contract = PullRequestMetadata::Contract.load(File.join(ROOT, '.github/pr-automation.json'))

    assert_includes body, '- Start date: 2026-10-04'
    assert_includes body, '- Target date: 2026-10-04'
    assert_empty PullRequestMetadata.validate(title: 'chore(mac): update emoji catalog to Emoji 17.0', body: body, contract: contract)
  end

  def test_pr_quality_runs_the_complete_validator_and_cleans_payloads
    install_workflow_fixture
    document = File.read(File.join(ROOT, 'CONTRIBUTING.md'))
    title = document.match(/Example title: `([^`]+)`/)[1]
    body = document.match(/^  ```markdown\n(.*?)^  ```[ \t]*$/m)[1].gsub(/^  /, '')
    cases = {
      'complete' => [body, nil],
      'later validation entry' => [body.sub(/^- Reason:.*$/, '- Reason:'), 'Validation entry 4'],
      'missing risk' => [body.sub(/^- Risk:.*$/, '- Risk:'), 'non-empty Risk'],
      'invalid date' => [body.sub(/^- Target date:.*$/, '- Target date: 2026-02-30'), 'valid date'],
      'missing start date' => [body.sub(/^- Start date:.*\n/, ''), 'non-empty Start date'],
      'missing target date' => [body.sub(/^- Target date:.*\n/, ''), 'non-empty Target date'],
      'blank date' => [body.sub(/^- Start date:.*$/, '- Start date:'), 'non-empty Start date'],
      'comment placeholder' => [body.sub(/^- Target date:.*$/, '- Target date: <!-- YYYY-MM-DD -->'), 'non-empty Target date'],
      'duplicate date' => [body.sub(/^- Start date:.*$/, "- Start date: 2026-10-05\n- Start date:"), 'non-empty Start date'],
      'reversed dates' => [body.sub(/^- Target date:.*$/, '- Target date: 2026-10-04'), 'on or after Start date']
    }
    cleanup = step('pr-quality-gates', 'Remove pull request metadata files')
    assert_equal 'always()', cleanup.fetch('if')

    cases.each do |name, (candidate, expected_error)|
      output, status = run_step(step('pr-quality-gates', 'Validate title and body'),
                               'PR_TITLE' => title, 'PR_BODY' => candidate)
      assert_equal expected_error.nil?, status.success?, "#{name}: #{output}"
      assert_includes output, expected_error if expected_error
      assert_equal candidate, File.read(File.join(@directory, 'pr-body.md')), name

      output, status = run_step(cleanup)
      assert status.success?, output
      %w[pr-title.txt pr-body.md].each do |filename|
        refute File.exist?(File.join(@directory, filename)), "#{name}: #{filename} was not removed"
      end
    end
  end

  def test_missing_token_fails_before_any_repository_mutation
    output, status = run_step(step('emoji-catalog-update', 'Create an update pull request'), 'GH_TOKEN' => '')
    refute status.success?
    assert_includes output, 'PROJECT_AUTOMATION_TOKEN is required'
    assert_empty calls
  end

  def test_pr_creation_permission_failure_propagates
    _output, status = run_step(step('emoji-catalog-update', 'Create an update pull request'), 'API_EXIT' => '7')
    assert_equal 7, status.exitstatus
  end

  def test_human_author_is_assigned
    assert_assignment('contributor', 'contributor')
  end

  def test_bot_is_assigned_to_configured_maintainer
    assign = step('pr-automation', 'Ensure the pull request has an assignee')
    assert_equal "github.event.action != 'closed'", assign.fetch('if')
    assert_assignment('github-actions[bot]', 'fixture-maintainer')
  end

  def test_existing_assignment_is_preserved
    output, status = run_step(step('pr-automation', 'Ensure the pull request has an assignee'), 'ASSIGNEE_COUNT' => '1')
    assert status.success?, output
    assert_empty calls.select { |call| call['args'].include?('POST') }
  end

  def test_missing_bot_maintainer_fails_without_assignment
    File.write(File.join(@directory, '.github/project-automation.json'), '{"project":{}}')
    _output, status = run_step(step('pr-automation', 'Ensure the pull request has an assignee'), 'PR_AUTHOR' => 'dependabot[bot]')
    refute status.success?
    assert_empty calls.select { |call| call['args'].include?('POST') }
  end

  def test_assignment_api_failure_propagates
    _output, status = run_step(step('pr-automation', 'Ensure the pull request has an assignee'), 'API_EXIT' => '7')
    assert_equal 7, status.exitstatus
  end

  def test_web_checks_have_scripts_and_reject_missing_or_failing_checks
    scripts = JSON.parse(File.read(File.join(ROOT, 'web/package.json'))).fetch('scripts')
    package_path = File.join(@directory, 'web/package.json')
    FileUtils.mkdir_p(File.dirname(package_path))
    { 'Lint' => 'lint', 'Test' => 'test' }.each do |name, script|
      check = step('web-ci', name)
      assert_equal "npm run #{script}", check.fetch('run')
      assert_equal 'web', check.fetch('working-directory')
      refute_empty scripts.fetch(script)

      File.write(package_path, JSON.generate(scripts: {}))
      output, status = run_step(check, 'NPM_CONFIG_CACHE' => File.join(@directory, 'npm-cache'))
      refute status.success?, output
      assert_includes output, 'Missing script:'

      File.write(package_path, JSON.generate(scripts: { script => 'node -e "process.exit(7)"' }))
      output, status = run_step(check, 'NPM_CONFIG_CACHE' => File.join(@directory, 'npm-cache'))
      assert_equal 7, status.exitstatus, output

      File.write(package_path, JSON.generate(scripts: { script => 'node -e "console.log(\'fixture check ran\')"' }))
      output, status = run_step(check, 'NPM_CONFIG_CACHE' => File.join(@directory, 'npm-cache'))
      assert status.success?, output
      assert_includes output, 'fixture check ran'
    end
  end

  def test_web_codeql_excludes_only_generated_sparkle_relocation_maps
    workflow = YAML.load_file(File.join(ROOT, '.github/workflows/web-ci.yml'))
    initialization = workflow.fetch('jobs').fetch('build').fetch('steps').find do |entry|
      entry.fetch('uses', '').start_with?('github/codeql-action/init@')
    end
    config = YAML.load_file(File.join(ROOT, initialization.fetch('with').fetch('config-file')))
    assert_equal ['name', 'paths-ignore'], config.keys.sort
    patterns = config.fetch('paths-ignore')
    excluded = lambda { |path| patterns.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_PATHNAME) } }
    maps = Dir.glob('mac/Vendor/Sparkle.xcframework/**/Relocations/**/*.yml', base: ROOT)
    refute_empty maps
    maps.each { |path| assert excluded.call(path), path }
    [
      'web/src/app.ts', '.github/workflows/web-ci.yml',
      'mac/Sources/ZislaKit/UpdateService.swift',
      'mac/Vendor/Sparkle.xcframework/macos-arm64_x86_64/config.yml',
      'mac/Vendor/Sparkle.xcframework/macos-arm64_x86_64/dSYMs/Sparkle.framework.dSYM/Contents/Resources/config.yml',
      'mac/Vendor/Other/Contents/Resources/Relocations/aarch64/config.yml'
    ].each { |path| refute excluded.call(path), path }
  end

  def test_dependency_review_pin_declares_an_exact_release_version
    source = File.read(File.join(ROOT, '.github/workflows/dependency-review.yml'))
    review = YAML.load(source).fetch('jobs').fetch('review').fetch('steps').find do |entry|
      entry.fetch('uses', '').start_with?('actions/dependency-review-action@')
    end
    reference = review.fetch('uses')
    assert_match(/\Aactions\/dependency-review-action@[0-9a-f]{40}\z/, reference)
    assert_match(/#{Regexp.escape(reference)}[ \t]+# v\d+\.\d+\.\d+[ \t]*$/, source,
                 'Dependency Review must declare an exact release version because its major branch moves.')
  end

  def test_swift_required_check_rejects_incomplete_shards_and_smoke_checks
    aggregate = step('swift-tests', 'Require every Swift test shard and smoke check')
    environment = {
      'GATE_RESULT' => 'success', 'SKIP' => 'false', 'RELEVANT' => 'true',
      'TEST_RESULT' => 'success', 'SMOKE_RESULT' => 'success'
    }
    output, status = run_step(aggregate, environment)
    assert status.success?, output

    %w[GATE_RESULT TEST_RESULT SMOKE_RESULT].each do |result|
      %w[failure cancelled skipped].each do |outcome|
        output, status = run_step(aggregate, environment.merge(result => outcome))
        refute status.success?, "#{result}=#{outcome}: #{output}"
      end
    end

    [{ 'SKIP' => 'true' }, { 'RELEVANT' => 'false' }].each do |decision|
      skipped = environment.merge('TEST_RESULT' => 'skipped', 'SMOKE_RESULT' => 'skipped').merge(decision)
      output, status = run_step(aggregate, skipped)
      assert status.success?, output
      output, status = run_step(aggregate, skipped.merge('GATE_RESULT' => 'failure'))
      refute status.success?, output
    end
  end

  def test_swift_formatting_propagates_download_checksum_and_formatter_failures
    formatting = step('ci-lint', 'Check Swift formatting')
    environment = formatting.fetch('env')
    assert_equal '0.64.8', environment.fetch('SWIFTFORMAT_VERSION')
    assert_match(/\A[0-9a-f]{64}\z/, environment.fetch('SWIFTFORMAT_SHA256'))
    File.write(File.join(@directory, 'bin/curl'), <<~'SCRIPT')
      #!/usr/bin/env ruby
      exit ENV.fetch('DOWNLOAD_EXIT', '0').to_i unless ENV.fetch('DOWNLOAD_EXIT', '0') == '0'
      abort 'wrong release URL' unless ARGV.last == "https://github.com/nicklockwood/SwiftFormat/releases/download/#{ENV.fetch('SWIFTFORMAT_VERSION')}/swiftformat_linux.zip"
      File.write(ARGV.fetch(ARGV.index('--output') + 1), 'fixture archive')
    SCRIPT
    File.write(File.join(@directory, 'bin/sha256sum'), <<~'SCRIPT')
      #!/usr/bin/env ruby
      abort 'missing release checksum' unless STDIN.read == "#{ENV.fetch('SWIFTFORMAT_SHA256')}  #{ENV.fetch('RUNNER_TEMP')}/swiftformat.zip\n"
      exit ENV.fetch('CHECKSUM_EXIT', '0').to_i
    SCRIPT
    File.write(File.join(@directory, 'bin/unzip'), <<~'SCRIPT')
      #!/usr/bin/env ruby
      require 'fileutils'
      temporary = ENV.fetch('RUNNER_TEMP')
      abort 'wrong archive extraction' unless ARGV == ['-q', "#{temporary}/swiftformat.zip", '-d', temporary, 'swiftformat_linux']
      FileUtils.cp(File.join(temporary, 'formatter-fixture'), File.join(temporary, 'swiftformat_linux'))
    SCRIPT
    File.write(File.join(@directory, 'formatter-fixture'), <<~'SCRIPT')
      #!/usr/bin/env ruby
      abort 'format check must be read-only and use the project configuration' unless ARGV == ['mac', '--config', '.swiftformat', '--cache', 'ignore', '--lint']
      File.write(File.join(ENV.fetch('RUNNER_TEMP'), 'formatter-ran'), 'checked')
      exit ENV.fetch('FORMATTER_EXIT', '0').to_i
    SCRIPT
    %w[bin/curl bin/sha256sum bin/unzip formatter-fixture].each do |path|
      File.chmod(0o755, File.join(@directory, path))
    end
    cleanup = step('ci-lint', 'Remove SwiftFormat artifacts')
    assert_equal 'always()', cleanup.fetch('if')

    [{}, { 'FORMATTER_EXIT' => '1' }, { 'FORMATTER_EXIT' => '7' },
     { 'DOWNLOAD_EXIT' => '23' }, { 'CHECKSUM_EXIT' => '9' }].each do |fault|
      FileUtils.rm_f(File.join(@directory, 'formatter-ran'))
      output, status = run_step(formatting, environment.merge(fault))
      assert_equal fault.values.first.to_i, status.exitstatus, "#{fault}: #{output}"
      assert_equal fault.keys.none? { |key| key != 'FORMATTER_EXIT' },
                   File.exist?(File.join(@directory, 'formatter-ran')), "#{fault}: formatter execution"
      output, status = run_step(cleanup)
      assert status.success?, output
      %w[swiftformat_linux swiftformat.zip].each do |filename|
        refute File.exist?(File.join(@directory, filename)), "#{fault}: #{filename} was not removed"
      end
    end
  end

  def test_swift_codeql_budget_leaves_time_for_the_unfinished_build_and_analysis
    job = YAML.load_file(File.join(ROOT, '.github/workflows/swift-tests.yml')).fetch('jobs').fetch('codeql')
    budget = job.fetch('timeout-minutes') * 60
    # Job 122175893191 completed in 32m04s. Job 122156969465 was cancelled after
    # 58m21s of building, before the app finished or analysis started. Reuse the
    # successful job's app, analysis, and cleanup durations as a completion reserve.
    scenarios = {
      'completed main scan' => [64, 1573, 277, 10],
      'timed-out PR build with a completion reserve' => [112, 3501, 457, 277, 10]
    }
    scenarios.each do |scenario, stages|
      assert_operator budget, :>=, stages.sum, "#{scenario} needs at least #{stages.sum}s"
    end
  end

  def test_swift_codeql_resolves_metal_before_initializing_the_tracer
    jobs = YAML.load_file(File.join(ROOT, '.github/workflows/swift-tests.yml')).fetch('jobs')
    steps = jobs.fetch('codeql').fetch('steps')
    install = steps.find { |entry| entry['name'] == 'Install Metal toolchain' }
    build = steps.find { |entry| entry['name'] == 'Build all Swift products for CodeQL' }
    assert_equal 'metal', install.fetch('id')
    assert_operator install.fetch('timeout-minutes'), :<=, 5
    assert_operator steps.index(install), :<, steps.index { |entry| entry.fetch('uses', '').start_with?('github/codeql-action/init@') }
    assert_equal '${{ steps.metal.outputs.compiler }}', build.fetch('env').fetch('ZISLA_METAL_COMPILER')
    %w[test-suites app-smoke].each do |job|
      prepare = jobs.fetch(job).fetch('steps').find { |entry| entry['name'] == install.fetch('name') }
      assert_equal install.fetch('run'), prepare.fetch('run')
      assert_equal install.fetch('working-directory'), prepare.fetch('working-directory')
    end

    script = '.github/scripts/install-metal-toolchain.sh'
    FileUtils.mkdir_p(File.join(@directory, File.dirname(script)))
    FileUtils.cp(File.join(ROOT, script), File.join(@directory, script))
    compiler = File.join(@directory, 'downloaded toolchain/usr/bin/metal')
    FileUtils.mkdir_p(File.dirname(compiler))
    File.write(compiler, <<~'SCRIPT')
      #!/usr/bin/env ruby
      abort 'unexpected compiler probe' unless ARGV == ['--version']
      installed = File.exist?(File.join(ENV.fetch('RUNNER_TEMP'), 'installed'))
      if ENV['METAL_STATE'] == 'unusable' && !installed
        exit 1
      elsif ENV['METAL_STATE'] == 'delayed-after-download' && installed
        attempts_file = File.join(ENV.fetch('RUNNER_TEMP'), 'metal-attempts')
        attempts = File.exist?(attempts_file) ? File.read(attempts_file).to_i : 0
        File.write(attempts_file, (attempts + 1).to_s)
        exit 1 if attempts.zero?
      end
    SCRIPT
    File.chmod(0o755, compiler)
    %w[xcodebuild xcrun].each do |name|
      tool = File.join(@directory, 'bin', name)
      File.write(tool, <<~'SCRIPT')
        #!/usr/bin/env ruby
        require 'json'
        name = File.basename($PROGRAM_NAME)
        File.open(ENV.fetch('CAPTURE'), 'a') { |file| file.puts JSON.generate(command: name, args: ARGV) }
        if name == 'xcodebuild'
          abort 'unexpected component' unless ARGV == %w[-downloadComponent MetalToolchain]
          exit 42 if ENV['METAL_STATE'] == 'download-failed'
          File.write(File.join(ENV.fetch('RUNNER_TEMP'), 'installed'), '')
        else
          abort 'unexpected Metal lookup' unless ARGV == %w[--find metal]
          state = ENV['METAL_STATE']
          installed = File.exist?(File.join(ENV.fetch('RUNNER_TEMP'), 'installed'))
          abort 'Metal toolchain unavailable' if state == 'missing-after-download' || (%w[missing download-failed delayed-after-download].include?(state) && !installed)
          puts File.join(ENV.fetch('RUNNER_TEMP'), 'downloaded toolchain/usr/bin/metal')
        end
      SCRIPT
      File.chmod(0o755, tool)
    end
    output_path = File.join(@directory, 'outputs')
    %w[installed missing unusable delayed-after-download download-failed missing-after-download].each do |state|
      File.write(output_path, '')
      File.write(File.join(@directory, 'calls.jsonl'), '')
      FileUtils.rm_f(File.join(@directory, 'installed'))
      FileUtils.rm_f(File.join(@directory, 'metal-attempts'))
      output, status = run_step(
        install,
        'GITHUB_OUTPUT' => output_path,
        'METAL_STATE' => state,
        'METAL_TOOLCHAIN_VERIFY_DELAY_SECONDS' => '0',
        'METAL_TOOLCHAIN_VERIFY_ATTEMPTS' => '3'
      )
      if %w[download-failed missing-after-download].include?(state)
        refute status.success?, output
        assert_empty File.read(output_path)
        assert_equal 42, status.exitstatus if state == 'download-failed'
      else
        assert status.success?, output
        assert_equal "compiler=#{compiler}\n", File.read(output_path)
        expected = case state
                   when 'installed' then %w[xcrun]
                   when 'delayed-after-download' then %w[xcrun xcodebuild xcrun xcrun]
                   else %w[xcrun xcodebuild xcrun]
                   end
        assert_equal expected, calls.map { |call| call.fetch('command') }, state
      end
    end
  end

  def test_swift_suite_budget_leaves_time_after_the_recorded_runner_timeout
    job = YAML.load_file(File.join(ROOT, '.github/workflows/swift-tests.yml')).fetch('jobs').fetch('test-suites')
    # Job 126661163650 exceeded 30 minutes while its isolated suites were still running.
    assert_operator job.fetch('timeout-minutes') * 60, :>=, 30 * 60 + 5 * 60
  end

  def test_issue_timeline_tracks_close_and_reopen_without_losing_edits
    install_workflow_fixture
    event = workflow_event('issue', 'closed', closed_at: '2026-10-05T02:30:00Z')
    install_event(event, current_resource: event.fetch('issue').merge('body' => 'Latest user edit'))

    output, status = run_timeline_step('issue-automation', 'Synchronize issue timeline')
    assert status.success?, output
    body = JSON.parse(File.read(File.join(@directory, 'resource.json'))).fetch('body')
    assert_includes body, 'Latest user edit'
    assert_includes body, '- Ended: 2026-10-05 10:30:00 UTC+08:00'

    event['issue']['state'] = 'open'
    install_event(event, current_resource: event.fetch('issue').merge('body' => body))
    output, status = run_timeline_step('issue-automation', 'Synchronize issue timeline')
    assert status.success?, output
    body = JSON.parse(File.read(File.join(@directory, 'resource.json'))).fetch('body')
    refute_includes body, '- Ended:'
    assert_includes body, 'Latest user edit'

    output, status = run_timeline_step('issue-automation', 'Synchronize issue timeline')
    assert status.success?, output
    assert_equal 2, calls.count { |call| call['args'].include?('PATCH') }
  end

  def test_pull_request_timeline_uses_current_merge_time_across_beijing_midnight
    install_workflow_fixture
    event = workflow_event('pull_request', 'closed',
      closed_at: '2026-10-04T02:29:59Z', merged_at: '2026-10-04T02:30:00Z')
    current = workflow_event('pull_request', 'closed',
      closed_at: '2026-10-05T15:59:59Z', merged_at: '2026-10-05T16:30:00Z').fetch('pull_request')
    install_event(event, current_resource: current.merge('body' => 'Review body'))

    output, status = run_timeline_step('pr-automation', 'Synchronize pull request timeline')
    assert status.success?, output
    assert_includes JSON.parse(File.read(File.join(@directory, 'resource.json'))).fetch('body'),
                    '- Ended: 2026-10-06 00:30:00 UTC+08:00'
    assert calls.any? { |call| call['args'].include?('repos/fixture/repository/pulls/153') }
  end

  def test_timeline_read_failure_cannot_patch_the_body
    install_workflow_fixture
    install_event(workflow_event('issue', 'open'))

    _output, status = run_timeline_step('issue-automation', 'Synchronize issue timeline', 'GH_READ_EXIT' => '7')
    assert_equal 7, status.exitstatus
    assert_empty calls.select { |call| call['args'].include?('PATCH') }
  end

  def test_close_events_run_only_the_timeline_and_cleanup_steps
    {
      'issue-automation' => 'issues',
      'pr-automation' => 'pull_request_target'
    }.each do |workflow_name, trigger|
      workflow = YAML.load_file(File.join(ROOT, '.github/workflows', "#{workflow_name}.yml"))
      assert_includes workflow.fetch(true).fetch(trigger).fetch('types'), 'closed'
      steps = workflow.fetch('jobs').fetch('automate').fetch('steps')
      assert_equal 'checkout', steps.first.fetch('id')
      timeline = steps.find { |entry| entry.fetch('name', '').match?(/Synchronize .* timeline/) }
      assert_equal "${{ !cancelled() && steps.checkout.outcome == 'success' }}", timeline.fetch('if')
      skipped = steps.select { |entry| entry['name'] && entry['name'] !~ /Synchronize .* timeline|Remove .* metadata files/ }
      skipped.each do |entry|
        assert_equal "github.event.action != 'closed'", entry.fetch('if'), entry.fetch('name')
      end
    end
  end

  def test_project_workflow_writes_dates_for_open_closed_merge_and_reopen
    install_workflow_fixture
    install_project_fields
    cases = [
      [workflow_event('issue', 'open'), '2026-10-04', nil],
      [workflow_event('issue', 'closed', closed_at: '2026-10-05T02:30:00Z'), '2026-10-04', '2026-10-05'],
      [workflow_event('pull_request', 'closed', closed_at: '2026-10-05T02:29:59Z',
        merged_at: '2026-10-05T02:30:00Z'), '2026-10-04', '2026-10-05'],
      [workflow_event('issue', 'open'), '2026-10-04', nil]
    ]

    cases.each do |event, submitted, ended|
      install_event(event)
      File.write(File.join(@directory, 'calls.jsonl'), '')
      output, status = run_project_step
      assert status.success?, output
      updates = graphql_calls('updateProjectV2ItemFieldValue')
      assert updates.any? { |call| call['args'].include?("date=#{submitted}") && call['args'].include?('fieldId=submitted-id') }
      if ended
        assert updates.any? { |call| call['args'].include?("date=#{ended}") && call['args'].include?('fieldId=ended-id') }
        assert_empty graphql_calls('clearProjectV2ItemFieldValue')
      else
        assert graphql_calls('clearProjectV2ItemFieldValue').any? { |call| call['args'].include?('fieldId=ended-id') }
      end
    end
  end

  def test_project_workflow_uses_current_state_when_an_old_event_is_replayed
    install_workflow_fixture
    install_project_fields
    %w[issue pull_request].product(%w[open closed]).each do |kind, state|
      old_state = state == 'open' ? 'closed' : 'open'
      event = workflow_event(kind, old_state, closed_at: '2026-10-05T02:30:00Z')
      current = workflow_event(kind, state, closed_at: '2026-10-06T02:30:00Z').fetch(kind)
      install_event(event, current_resource: current)
      File.write(File.join(@directory, 'calls.jsonl'), '')

      output, status = run_project_step
      assert status.success?, output
      updates = graphql_calls('updateProjectV2ItemFieldValue')
      if state == 'closed'
        assert updates.any? { |call| call['args'].include?('date=2026-10-06') && call['args'].include?('fieldId=ended-id') }
        assert updates.any? { |call| call['args'].include?('optionId=done-id') }
      else
        refute updates.any? { |call| call['args'].include?('fieldId=ended-id') }
        assert graphql_calls('clearProjectV2ItemFieldValue').any? { |call| call['args'].include?('fieldId=ended-id') }
      end
    end
  end

  def test_project_workflow_synchronizes_pull_request_schedule_from_the_current_body
    install_workflow_fixture
    install_project_fields
    event = workflow_event('pull_request', 'open')
    event['pull_request']['body'] = "## GitHub Project\n- Start date: 2026-10-01\n- Target date: 2026-10-10\n"
    current = event['pull_request'].merge('body' => "## GitHub Project\n- Start date: 2026-10-02\n- Target date: 2026-10-12\n")
    install_event(event, current_resource: current)

    output, status = run_project_step
    assert status.success?, output
    updates = graphql_calls('updateProjectV2ItemFieldValue')
    assert updates.any? { |call| call['args'].include?('fieldId=started-id') && call['args'].include?('date=2026-10-02') }
    assert updates.any? { |call| call['args'].include?('fieldId=target-id') && call['args'].include?('date=2026-10-12') }
    assert updates.any? { |call| call['args'].include?('fieldId=submitted-id') && call['args'].include?('date=2026-10-04') }
    assert_equal ['ended-id'], graphql_calls('clearProjectV2ItemFieldValue').map { |call| call['args'].find { |arg| arg.start_with?('fieldId=') }.delete_prefix('fieldId=') }
  end

  def test_project_workflow_creates_missing_schedule_fields_for_a_pull_request
    install_workflow_fixture
    install_project_fields([])
    event = workflow_event('pull_request', 'open')
    event['pull_request']['body'] = "## GitHub Project\n- Start date: 2026-10-01\n- Target date: 2026-10-10\n"
    install_event(event)

    output, status = run_project_step
    assert status.success?, output
    assert_equal ['End date', 'Start date', 'Submitted date', 'Target date'],
                 JSON.parse(File.read(File.join(@directory, 'fields.json'))).map { |field| field['name'] }.sort
    updates = graphql_calls('updateProjectV2ItemFieldValue')
    assert updates.any? { |call| call['args'].include?('fieldId=started-id') && call['args'].include?('date=2026-10-01') }
    assert updates.any? { |call| call['args'].include?('fieldId=target-id') && call['args'].include?('date=2026-10-10') }
  end

  def test_invalid_pull_request_schedule_cannot_mutate_the_project
    install_workflow_fixture
    install_project_fields
    event = workflow_event('pull_request', 'open')
    event['pull_request']['body'] = "## GitHub Project\n- Target date: 2026-02-30\n"
    install_event(event)

    output, status = run_project_step
    refute status.success?
    assert_includes output, 'Target date'
    assert_empty calls.select { |call| call['args'].include?('graphql') }
  end

  def test_blank_or_removed_schedule_preserves_project_values
    install_workflow_fixture
    bodies = ['', "## GitHub Project\n- Start date: <!-- YYYY-MM-DD -->\n- Target date: \n"]
    bodies.each do |body|
      install_project_fields
      event = workflow_event('pull_request', 'open')
      event['pull_request']['body'] = body
      install_event(event)
      File.write(File.join(@directory, 'calls.jsonl'), '')

      output, status = run_project_step
      assert status.success?, output
      mutations = graphql_calls('updateProjectV2ItemFieldValue') + graphql_calls('clearProjectV2ItemFieldValue')
      refute mutations.any? { |call| (call['args'] & %w[fieldId=started-id fieldId=target-id]).any? }
      assert_empty graphql_calls('createProjectV2Field')
    end
  end

  def test_each_schedule_date_can_be_supplied_independently
    install_workflow_fixture
    { 'Start date' => 'started-id', 'Target date' => 'target-id' }.each do |name, field_id|
      install_project_fields
      event = workflow_event('pull_request', 'open')
      event['pull_request']['body'] = "## GitHub Project\n- #{name}: 2026-10-10\n"
      install_event(event)
      File.write(File.join(@directory, 'calls.jsonl'), '')

      output, status = run_project_step
      assert status.success?, output
      updates = graphql_calls('updateProjectV2ItemFieldValue')
      assert updates.any? { |call| call['args'].include?("fieldId=#{field_id}") && call['args'].include?('date=2026-10-10') }
      other_id = field_id == 'started-id' ? 'target-id' : 'started-id'
      mutations = updates + graphql_calls('clearProjectV2ItemFieldValue')
      refute mutations.any? { |call| call['args'].include?("fieldId=#{other_id}") }
    end
  end

  def test_schedule_is_preserved_across_merge_and_reopen
    install_workflow_fixture
    install_project_fields
    %w[closed open].each do |state|
      event = workflow_event('pull_request', state, merged_at: '2026-10-05T02:30:00Z')
      event['pull_request']['body'] = "## GitHub Project\n- Start date: 2026-10-01\n- Target date: 2026-10-10\n"
      install_event(event)
      File.write(File.join(@directory, 'calls.jsonl'), '')

      output, status = run_project_step
      assert status.success?, output
      updates = graphql_calls('updateProjectV2ItemFieldValue')
      assert updates.any? { |call| call['args'].include?('fieldId=started-id') && call['args'].include?('date=2026-10-01') }
      assert updates.any? { |call| call['args'].include?('fieldId=target-id') && call['args'].include?('date=2026-10-10') }
      if state == 'closed'
        assert updates.any? { |call| call['args'].include?('fieldId=ended-id') && call['args'].include?('date=2026-10-05') }
        assert_empty graphql_calls('clearProjectV2ItemFieldValue')
      else
        assert_equal 1, graphql_calls('clearProjectV2ItemFieldValue').size
        assert graphql_calls('clearProjectV2ItemFieldValue').first['args'].include?('fieldId=ended-id')
      end
    end
  end

  def test_project_workflow_uses_current_merge_day_and_preserves_schedule
    install_workflow_fixture
    install_project_fields
    event = workflow_event('pull_request', 'closed',
      closed_at: '2026-10-04T02:29:59Z', merged_at: '2026-10-04T02:30:00Z')
    current = workflow_event('pull_request', 'closed',
      closed_at: '2026-10-05T15:59:59Z', merged_at: '2026-10-05T16:30:00Z').fetch('pull_request')
    current['body'] = "## GitHub Project\n- Start date: 2026-10-01\n- Target date: 2026-10-10\n"
    install_event(event, current_resource: current)

    output, status = run_project_step
    assert status.success?, output
    dates = graphql_calls('updateProjectV2ItemFieldValue').filter_map do |call|
      date = call['args'].find { |arg| arg.start_with?('date=') }
      [call['args'].find { |arg| arg.start_with?('fieldId=') }, date] if date
    end.to_h
    assert_equal({ 'fieldId=submitted-id' => 'date=2026-10-04',
                   'fieldId=ended-id' => 'date=2026-10-06',
                   'fieldId=started-id' => 'date=2026-10-01',
                   'fieldId=target-id' => 'date=2026-10-10' }, dates)
    assert_empty graphql_calls('clearProjectV2ItemFieldValue')
  end

  def test_wrong_schedule_field_type_fails_before_item_mutations
    install_workflow_fixture
    %w[Start Target].each do |name|
      install_project_fields([{ 'id' => 'wrong-id', 'name' => "#{name} date", 'dataType' => 'TEXT' }])
      event = workflow_event('pull_request', 'open')
      event['pull_request']['body'] = "## GitHub Project\n- #{name} date: 2026-10-10\n"
      install_event(event)
      File.write(File.join(@directory, 'calls.jsonl'), '')

      output, status = run_project_step
      refute status.success?
      assert_includes output, 'not a DATE field'
      assert_empty graphql_calls('updateProjectV2ItemFieldValue')
    end
  end

  def test_project_resource_read_failure_cannot_mutate_the_project
    install_workflow_fixture
    install_project_fields
    install_event(workflow_event('issue', 'open'))

    _output, status = run_project_step('GH_READ_EXIT' => '7')
    assert_equal 7, status.exitstatus
    assert_empty calls.select { |call| call['args'].include?('graphql') }
  end

  def test_project_workflow_creates_missing_date_fields
    install_workflow_fixture
    install_project_fields([])
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step
    assert status.success?, output
    assert_equal 2, graphql_calls('createProjectV2Field').length
    assert_equal %w[End\ date Submitted\ date],
                 JSON.parse(File.read(File.join(@directory, 'fields.json'))).map { |field| field['name'] }.sort
  end

  def test_project_workflow_accepts_a_concurrent_field_creation
    install_workflow_fixture
    install_project_fields([])
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step('CREATE_MODE' => 'race')
    assert status.success?, output
    assert_equal 2, graphql_calls('createProjectV2Field').length
  end

  def test_project_workflow_rejects_wrong_field_type_before_item_mutations
    install_workflow_fixture
    install_project_fields([{ 'id' => 'wrong-id', 'name' => 'Submitted date', 'dataType' => 'TEXT' }])
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step
    refute status.success?
    assert_includes output, 'not a DATE field'
    assert_empty graphql_calls('updateProjectV2ItemFieldValue')
  end

  def test_project_workflow_propagates_field_creation_permission_failure
    install_workflow_fixture
    install_project_fields([])
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step('CREATE_MODE' => 'permission')
    refute status.success?
    assert_includes output, 'Could not create the DATE field'
    assert_empty graphql_calls('updateProjectV2ItemFieldValue')
  end

  def test_project_workflow_propagates_date_graphql_error
    install_workflow_fixture
    install_project_fields
    install_event(workflow_event('issue', 'closed', closed_at: '2026-10-05T02:30:00Z'))

    output, status = run_project_step('GH_MUTATION_ERROR' => 'date')
    refute status.success?
    assert_includes output, 'date mutation rejected'
  end

  def test_project_workflow_stops_on_project_query_graphql_error
    install_workflow_fixture
    install_project_fields
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step('GH_READ_ERROR' => '1')
    refute status.success?
    assert_includes output, 'project query rejected'
    assert_empty graphql_calls('updateProjectV2ItemFieldValue')
  end

  def test_project_workflow_stops_on_field_creation_graphql_error
    install_workflow_fixture
    install_project_fields([])
    install_event(workflow_event('issue', 'open'))

    output, status = run_project_step('CREATE_MODE' => 'graphql_error')
    refute status.success?
    assert_includes output, 'Could not create the DATE field'
    assert_empty graphql_calls('updateProjectV2ItemFieldValue')
  end

  private

  def install_workflow_fixture
    FileUtils.mkdir_p(File.join(@directory, '.github/scripts'))
    %w[project-metadata.rb pr-metadata.rb timeline-metadata.rb].each do |name|
      FileUtils.cp(File.join(ROOT, '.github/scripts', name), File.join(@directory, '.github/scripts', name))
    end
    FileUtils.cp(File.join(ROOT, '.github/project-automation.json'), File.join(@directory, '.github/project-automation.json'))
    FileUtils.cp(File.join(ROOT, '.github/pr-automation.json'), File.join(@directory, '.github/pr-automation.json'))
    File.write(File.join(@directory, 'bin/gh'), <<~'SCRIPT')
      #!/usr/bin/env ruby
      require 'json'
      input = ARGV.include?('--input') ? File.read(ARGV[ARGV.index('--input') + 1]) : nil
      File.open(ENV.fetch('CAPTURE'), 'a') { |file| file.puts JSON.generate(args: ARGV, input: input) }
      if ARGV.include?('graphql')
        query = ARGV.find { |arg| arg.start_with?('query=') }.to_s
        fields = JSON.parse(File.read(ENV.fetch('FIELD_STATE')))
        case query
        when /query\(\$login:/
          if ENV['GH_READ_ERROR'] == '1'
            puts JSON.generate(errors: [{ message: 'project query rejected' }])
            exit
          end
          status = { id: 'status-id', name: 'Status', options: [
            { id: 'inbox-id', name: 'Inbox' }, { id: 'done-id', name: 'Done' }
          ] }
          puts JSON.generate(data: { user: { projectV2: {
            id: 'project-id', title: 'zisla Development', fields: { nodes: [status, *fields] }
          } } })
        when /query\(\$projectId:/
          puts JSON.generate([{ data: { node: { items: { nodes: [
            { id: 'item-id', content: { id: 'content-id' } }
          ], pageInfo: { hasNextPage: false, endCursor: nil } } } } }])
        when /createProjectV2Field/
          mode = ENV.fetch('CREATE_MODE', 'success')
          if mode == 'graphql_error'
            puts JSON.generate(errors: [{ message: 'field creation rejected' }])
            exit
          end
          if mode == 'permission'
            warn 'permission denied'
            exit 7
          end
          name = ARGV.find { |arg| arg.start_with?('name=') }.delete_prefix('name=')
          ids = { 'Submitted date' => 'submitted-id', 'End date' => 'ended-id',
                  'Start date' => 'started-id', 'Target date' => 'target-id' }
          fields << { 'id' => ids.fetch(name),
                      'name' => name, 'dataType' => 'DATE' }
          File.write(ENV.fetch('FIELD_STATE'), JSON.generate(fields))
          if mode == 'race'
            warn 'field already exists'
            exit 7
          end
          puts JSON.generate(data: { createProjectV2Field: { projectV2Field: { id: fields.last['id'] } } })
        when /updateProjectV2ItemFieldValue/
          if ENV['GH_MUTATION_ERROR'] == 'date' && ARGV.any? { |arg| arg.start_with?('date=') }
            puts JSON.generate(errors: [{ message: 'date mutation rejected' }])
          else
            puts JSON.generate(data: { updateProjectV2ItemFieldValue: { projectV2Item: { id: 'item-id' } } })
          end
        when /clearProjectV2ItemFieldValue/
          puts JSON.generate(data: { clearProjectV2ItemFieldValue: { projectV2Item: { id: 'item-id' } } })
        else
          warn "Unexpected GraphQL query: #{query}"
          exit 8
        end
      elsif ARGV.include?('PATCH')
        resource = JSON.parse(File.read(ENV.fetch('RESOURCE_PATH')))
        File.write(ENV.fetch('RESOURCE_PATH'), JSON.generate(resource.merge(JSON.parse(input))))
        puts '{}'
      else
        exit ENV.fetch('GH_READ_EXIT', '0').to_i unless ENV.fetch('GH_READ_EXIT', '0') == '0'
        puts File.read(ENV.fetch('RESOURCE_PATH'))
      end
    SCRIPT
    File.chmod(0o755, File.join(@directory, 'bin/gh'))
  end

  def install_project_fields(fields = [
    { 'id' => 'submitted-id', 'name' => 'Submitted date', 'dataType' => 'DATE' },
    { 'id' => 'ended-id', 'name' => 'End date', 'dataType' => 'DATE' },
    { 'id' => 'started-id', 'name' => 'Start date', 'dataType' => 'DATE' },
    { 'id' => 'target-id', 'name' => 'Target date', 'dataType' => 'DATE' }
  ])
    File.write(File.join(@directory, 'fields.json'), JSON.generate(fields))
  end

  def workflow_event(kind, state, closed_at: nil, merged_at: nil)
    { kind => { 'node_id' => 'content-id', 'number' => 153, 'body' => '', 'labels' => [],
                'state' => state, 'created_at' => '2026-10-03T16:30:00Z',
                'closed_at' => closed_at, 'merged_at' => merged_at } }
  end

  def install_event(event, current_resource: event.values.first)
    File.write(File.join(@directory, 'event.json'), JSON.generate(event))
    File.write(File.join(@directory, 'resource.json'), JSON.generate(current_resource))
  end

  def run_timeline_step(workflow, name, env = {})
    run_step(step(workflow, name), {
      'GITHUB_EVENT_PATH' => File.join(@directory, 'event.json'),
      'RESOURCE_PATH' => File.join(@directory, 'resource.json'),
      'ISSUE_NUMBER' => '153', 'PR_NUMBER' => '153'
    }.merge(env))
  end

  def run_project_step(env = {})
    run_step(step('project-automation', 'Add item and synchronize status'), {
      'GITHUB_EVENT_PATH' => File.join(@directory, 'event.json'),
      'RESOURCE_PATH' => File.join(@directory, 'resource.json'),
      'FIELD_STATE' => File.join(@directory, 'fields.json'),
      'PROJECT_TOKEN' => 'fixture-token'
    }.merge(env))
  end

  def graphql_calls(operation)
    calls.select do |call|
      call['args'].include?('graphql') && call['args'].any? { |arg| arg.start_with?('query=') && arg.include?(operation) }
    end
  end

  def step(workflow, name)
    YAML.load_file(File.join(ROOT, '.github/workflows', "#{workflow}.yml"))
        .fetch('jobs').values.flat_map { |job| job.fetch('steps') }.find { |entry| entry['name'] == name } || raise(name)
  end

  def run_step(step, env = {})
    directory = File.join(@directory, step.fetch('working-directory', '.'))
    Open3.capture2e({
      'PATH' => "#{@directory}/bin:#{ENV.fetch('PATH')}",
      'CAPTURE' => File.join(@directory, 'calls.jsonl'),
      'RUNNER_TEMP' => @directory,
      'GITHUB_REPOSITORY' => 'fixture/repository',
      'GH_TOKEN' => 'fixture-token',
      'BRANCH' => 'automation/fixture',
      'DEFAULT_BRANCH' => 'main',
      'PR_AUTHOR' => 'contributor',
      'PR_NUMBER' => '153'
    }.merge(env), 'bash', '-c', step.fetch('run'), chdir: directory)
  end

  def calls
    path = File.join(@directory, 'calls.jsonl')
    File.exist?(path) ? File.readlines(path).map { |line| JSON.parse(line) } : []
  end

  def assert_assignment(author, expected)
    output, status = run_step(step('pr-automation', 'Ensure the pull request has an assignee'), 'PR_AUTHOR' => author)
    assert status.success?, output
    mutations = calls.select { |call| call['args'].include?('POST') }
    assert_equal 1, mutations.length
    assert_equal({ 'assignees' => [expected] }, JSON.parse(mutations.first.fetch('input')))
  end
end

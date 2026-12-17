# frozen_string_literal: true

# Unit tests for main.rb.
# Run with: ruby test/test_main.rb

require 'coverage'
Coverage.start(lines: true)

require 'rspec/autorun'
require 'open3'
require 'tmpdir'
require 'rbconfig'
require 'fileutils'

MAIN_RB = File.expand_path('../main.rb', __dir__)
require MAIN_RB

# Prints one line per example, grouped by describe/context, plus a summary.
class ReadableFormatter
  RSpec::Core::Formatters.register self, :example_group_started, :example_group_finished,
                                   :example_passed, :example_failed, :example_pending,
                                   :dump_failures, :dump_summary

  def initialize(output)
    @output = output
    @depth = 0
  end

  def example_group_started(notification)
    @output.puts if @depth.zero?
    @output.puts "#{indent}#{notification.group.description}"
    @depth += 1
  end

  def example_group_finished(_notification)
    @depth -= 1
  end

  def example_passed(notification)
    @output.puts "#{indent}[PASS] #{notification.example.description}"
  end

  def example_failed(notification)
    @output.puts "#{indent}[FAIL] #{notification.example.description}"
  end

  def example_pending(notification)
    @output.puts "#{indent}[SKIP] #{notification.example.description}"
  end

  def dump_failures(notification)
    return if notification.failed_examples.empty?

    @output.puts "\nFailures:"
    notification.failed_examples.each_with_index do |example, index|
      @output.puts "\n  #{index + 1}) #{example.full_description}"
      @output.puts "     #{example.exception.class}: #{example.exception.message}".gsub("\n", "\n     ")
      location = example.exception.backtrace&.find { |l| l.include?(__dir__) || l.include?(MAIN_RB) }
      @output.puts "     # #{location}" if location
    end
  end

  def dump_summary(summary)
    @output.puts "\n#{summary.example_count} examples, #{summary.failure_count} failures, " \
                 "#{summary.pending_count} pending (#{summary.formatted_duration})"
  end

  private

  def indent
    '  ' * @depth
  end
end

RSpec.configure do |config|
  config.formatter = ReadableFormatter
  config.color = false
end

RSpec.describe 'main.rb' do
  around do |example|
    saved_env = ENV.to_h
    example.run
  ensure
    ENV.replace(saved_env)
  end

  describe '#get_env' do
    it 'returns the value when the variable is set' do
      ENV['AC_TEST_KEY'] = 'value'
      expect(get_env('AC_TEST_KEY')).to eq('value')
    end

    it 'returns nil when the variable is missing' do
      ENV.delete('AC_TEST_KEY')
      expect(get_env('AC_TEST_KEY')).to be_nil
    end

    it 'returns nil when the variable is empty' do
      ENV['AC_TEST_KEY'] = ''
      expect(get_env('AC_TEST_KEY')).to be_nil
    end
  end

  describe '#env_has_key' do
    it 'returns the value when the variable is set' do
      ENV['AC_TEST_KEY'] = 'value'
      expect(env_has_key('AC_TEST_KEY')).to eq('value')
    end

    it 'aborts with the key name when the variable is missing' do
      ENV.delete('AC_TEST_KEY')
      expect do
        expect { env_has_key('AC_TEST_KEY') }.to raise_error(SystemExit) { |e| expect(e.success?).to be(false) }
      end.to output("Missing AC_TEST_KEY.\n").to_stderr
    end

    it 'aborts with the key name when the variable is empty' do
      ENV['AC_TEST_KEY'] = ''
      expect do
        expect { env_has_key('AC_TEST_KEY') }.to raise_error(SystemExit) { |e| expect(e.success?).to be(false) }
      end.to output("Missing AC_TEST_KEY.\n").to_stderr
    end
  end

  describe '#getproject' do
    it 'resolves AC_PROJECT_PATH against AC_REPOSITORY_DIR' do
      ENV['AC_REPOSITORY_DIR'] = '/repo'
      ENV['AC_PROJECT_PATH'] = 'android'
      expect(getproject).to eq('/repo/android')
    end

    it 'defaults to the repository directory when AC_PROJECT_PATH is missing' do
      ENV['AC_REPOSITORY_DIR'] = '/repo'
      ENV.delete('AC_PROJECT_PATH')
      expect(getproject).to eq('/repo')
    end

    it 'defaults to the repository directory when AC_PROJECT_PATH is empty' do
      ENV['AC_REPOSITORY_DIR'] = '/repo'
      ENV['AC_PROJECT_PATH'] = ''
      expect(getproject).to eq('/repo')
    end

    it 'keeps an absolute AC_PROJECT_PATH as is' do
      ENV['AC_REPOSITORY_DIR'] = '/repo'
      ENV['AC_PROJECT_PATH'] = '/other/android'
      expect(getproject).to eq('/other/android')
    end

    it 'aborts when AC_REPOSITORY_DIR is missing' do
      ENV.delete('AC_REPOSITORY_DIR')
      expect do
        expect { getproject }.to raise_error(SystemExit) { |e| expect(e.success?).to be(false) }
      end.to output("Missing AC_REPOSITORY_DIR.\n").to_stderr
    end

    it 'aborts when AC_REPOSITORY_DIR is empty' do
      ENV['AC_REPOSITORY_DIR'] = ''
      expect do
        expect { getproject }.to raise_error(SystemExit) { |e| expect(e.success?).to be(false) }
      end.to output("Missing AC_REPOSITORY_DIR.\n").to_stderr
    end
  end

  describe 'required environment variables' do
    let(:tmpdir) { Dir.mktmpdir }
    after { FileUtils.rm_rf(tmpdir) }

    # All required variables are valid; the variable under test is overridden.
    # The module has no build.gradle in tmpdir, so even a fully valid
    # environment stops before any gradle command runs.
    let(:base_env) do
      {
        'AC_APPSWEEP_API_KEY' => 'test-key',
        'APPSWEEP_API_KEY' => nil,
        'AC_MODULE' => 'app',
        'AC_REPOSITORY_DIR' => tmpdir,
        'AC_PROJECT_PATH' => nil,
        'AC_APPSWEEP_VARIANT' => 'debug',
        'AC_ENV_FILE_PATH' => File.join(tmpdir, 'env')
      }
    end

    def run_main(env)
      Open3.capture3(env, "#{RbConfig.ruby} #{MAIN_RB}", chdir: tmpdir)
    end

    it 'stops before gradle when build.gradle does not exist' do
      _stdout, stderr, status = run_main(base_env)
      expect(status.success?).to be(false)
      expect(stderr).to include("#{File.join(tmpdir, 'app', 'build.gradle')} does not exist.")
    end

    # AC_APPSWEEP_API_KEY is the input exported to gradle as APPSWEEP_API_KEY.
    {
      'AC_APPSWEEP_API_KEY' => 'Missing AC_APPSWEEP_API_KEY.',
      'AC_ENV_FILE_PATH' => 'Missing AC_ENV_FILE_PATH.'
    }.each do |key, message|
      it "aborts when #{key} is missing" do
        _stdout, stderr, status = run_main(base_env.merge(key => nil))
        expect(status.success?).to be(false)
        expect(stderr).to include(message)
      end

      it "aborts when #{key} is empty" do
        _stdout, stderr, status = run_main(base_env.merge(key => ''))
        expect(status.success?).to be(false)
        expect(stderr).to include(message)
      end
    end
  end
end

# Print the coverage report after all examples have run.
RSpec.configure do |config|
  config.after(:suite) do
    lines = Coverage.result.fetch(MAIN_RB, {})[:lines] || []
    relevant = lines.compact
    covered = relevant.count(&:positive?)
    percent = relevant.empty? ? 0.0 : (covered * 100.0 / relevant.size)
    puts "\nCoverage report"
    puts format('  main.rb: %<covered>d / %<total>d lines (%<percent>.1f%%)',
                covered: covered, total: relevant.size, percent: percent)
    puts '  (top-level script body is exercised via subprocess and is not counted here)'
  end
end

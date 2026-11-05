# frozen_string_literal: true
# Bare-bones test framework (stdlib only) for the RailForge core suite.

module TestKit
  Error = Class.new(StandardError)

  def self.results
    @results ||= []
  end

  def self.test(name)
    yield
    results.push([true, name, nil])
  rescue StandardError, ScriptError => e
    results.push([false, name, "#{e.class}: #{e.message}  |  #{(e.backtrace || []).first(2).join(' <- ')}"])
  end

  def self.run_all
    results.each_with_index do |(ok, name, err), i|
      prefix = format('%02d', i + 1)
      if ok
        puts "  PASS #{prefix} #{name}"
      else
        puts "  FAIL #{prefix} #{name}"
        puts "       #{err}"
      end
    end
    failures = results.reject { |r| r[0] }
    puts ''
    puts "#{passes_pending_count(results)} passed, #{failures.length} failed, #{results.length} total"
    failures.empty?
  end

  def self.passes_pending_count(results)
    results.count { |r| r[0] }
  end

  # ---- assertions -------------------------------------------------

  def self.assert(cond, msg = 'assertion failed')
    raise Error, msg unless cond
  end

  def self.assert_equal(exp, act, msg = nil)
    raise Error, "#{msg || 'assert_equal'}: expected #{exp.inspect}, got #{act.inspect}" unless exp == act
  end

  def self.assert_in_delta(exp, act, d = 1.0e-6, msg = nil)
    raise Error, "#{msg || 'assert_in_delta'}: expected #{exp}±#{d}, got #{act}" unless (exp - act).abs <= d
  end

  def self.assert_nil(act, msg = nil)
    raise Error, "#{msg || 'assert_nil'}: expected nil, got #{act.inspect}" unless act.nil?
  end

  def self.assert_match(pattern, str, msg = nil)
    raise Error, "#{msg || 'assert_match'}: #{str.inspect} does not match #{pattern}" unless str.to_s.match?(pattern)
  end
end

# frozen_string_literal: true
# RailForge full core test suite runner.
#   ruby tests/run_tests.rb            (suite)
#   ruby tests/tc_units.rb             (individual files)

require_relative 'tc_units'
require_relative 'tc_polyline'
require_relative 'tc_planner'
require_relative 'tc_vault'
require_relative 'tc_memstore'
require_relative 'tc_license'
require_relative 'tc_updater'

exit(TestKit.run_all ? 0 : 1)

# Sets the Runner target's Release build to manual signing with the
# distribution certificate and App Store profile installed by the workflow.
# Reads BUNDLE_ID, TEAM_ID and PROFILE_NAME from the environment.
# Used only on CI; nothing here is committed back to the repo.

require 'xcodeproj'

project_path = ARGV[0] || 'ios/Runner.xcodeproj'
bundle_id = ENV.fetch('BUNDLE_ID')
team_id = ENV.fetch('TEAM_ID')
profile_name = ENV.fetch('PROFILE_NAME')

project = Xcodeproj::Project.open(project_path)

runner = project.targets.find { |t| t.name == 'Runner' }
abort 'Runner target not found' unless runner

runner.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = bundle_id
  settings['DEVELOPMENT_TEAM'] = team_id
  next unless config.name == 'Release'

  settings['CODE_SIGN_STYLE'] = 'Manual'
  settings['CODE_SIGN_IDENTITY'] = 'Apple Distribution'
  settings['CODE_SIGN_IDENTITY[sdk=iphoneos*]'] = 'Apple Distribution'
  settings['PROVISIONING_PROFILE_SPECIFIER'] = profile_name
end

tests = project.targets.find { |t| t.name == 'RunnerTests' }
tests&.build_configurations&.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = "#{bundle_id}.RunnerTests"
  config.build_settings['DEVELOPMENT_TEAM'] = team_id
end

project.save
puts "Runner signs with '#{profile_name}' for #{bundle_id} (team #{team_id})"

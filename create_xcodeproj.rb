require 'xcodeproj'

project_path = 'Prism.xcodeproj'
project = Xcodeproj::Project.new(project_path)

app_target = project.new_target(:application, 'Prism', :ios, '17.0')
test_target = project.new_target(:unit_test_bundle, 'PrismTests', :ios, '17.0')

app_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.prism.app'
  config.build_settings['SWIFT_VERSION'] = '5.9'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  config.build_settings['TARGETED_DEVICE_FAMILY'] = '2'
  config.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  config.build_settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
  config.build_settings['INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents'] = 'YES'
  config.build_settings['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
  config.build_settings['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad'] = 'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight'
  config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  config.build_settings['CURRENT_PROJECT_VERSION'] = '1'
  config.build_settings['MARKETING_VERSION'] = '1.0'
end

test_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.prism.app.tests'
  config.build_settings['SWIFT_VERSION'] = '5.9'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  config.build_settings['TARGETED_DEVICE_FAMILY'] = '2'
  config.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  config.build_settings['TEST_TARGET_NAME'] = 'Prism'
end

project.root_object.attributes['LastSwiftUpdateCheck'] = '1600'
project.root_object.attributes['LastUpgradeCheck'] = '1600'

main_group = project.main_group

source_dirs = %w[App Models Services Views]
source_dirs.each do |dir|
  group = main_group.find_subpath(dir, true)
  Dir.glob("#{dir}/**/*.swift").sort.each do |file|
    ref = group.new_file(file)
    app_target.source_build_phase.add_file_reference(ref)
  end
end

tests_group = main_group.find_subpath('Tests', true)
Dir.glob('Tests/**/*.swift').sort.each do |file|
  ref = tests_group.new_file(file)
  test_target.source_build_phase.add_file_reference(ref)
end

# Test target depends on app target for @testable import
app_target.add_dependency(test_target) if false

test_target.add_dependency(app_target)

project.save
puts "Created #{project_path}"

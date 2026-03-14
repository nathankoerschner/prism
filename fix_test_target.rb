require 'xcodeproj'

project = Xcodeproj::Project.open('Prism.xcodeproj')
app_target = project.targets.find { |t| t.name == 'Prism' }
test_target = project.targets.find { |t| t.name == 'PrismTests' }

# Ensure framework/product dependency
unless test_target.dependencies.any? { |d| d.target == app_target }
  test_target.add_dependency(app_target)
end

# Link against app product for unit tests
framework_phase = test_target.frameworks_build_phase
unless framework_phase.files_references.any? { |ref| ref.path == 'Prism.app' }
  framework_phase.add_file_reference(app_target.product_reference, true)
end

test_target.build_configurations.each do |config|
  config.build_settings['TEST_HOST'] = '$(BUILT_PRODUCTS_DIR)/Prism.app/Prism'
  config.build_settings['BUNDLE_LOADER'] = '$(TEST_HOST)'
  config.build_settings['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@loader_path/Frameworks']
end

project.save
puts 'Updated test target linkage and host settings.'

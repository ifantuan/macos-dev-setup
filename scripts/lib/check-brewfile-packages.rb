# frozen_string_literal: true

# 默认清单只使用官方源。直接加载当前定义，避免已安装记录掩盖下架的软件包。
require "bundle/brewfile"
require "cask/cask_loader"
require "formulary"

entries = ARGV.flat_map { |path| Homebrew::Bundle::Brewfile.read(file: path).entries }
packages = entries.filter_map do |entry|
  case entry.type
  when :brew then [:brew, entry.name]
  when :cask then [:cask, entry.options.fetch(:full_name)]
  end
end

problems = packages.uniq.sort.filter_map do |type, name|
  tap = type == :brew ? "homebrew/core" : "homebrew/cask"
  source = name.start_with?("#{tap}/") ? name : "#{tap}/#{name}"
  token = name.delete_prefix("#{tap}/")
  if type == :brew
    package = Formulary.factory(source)
    current = package.name
  else
    package = Cask::CaskLoader.load(source)
    current = package.token
  end

  if current != token
    "#{name}：软件包已改名为 #{current}，请更新清单"
  elsif package.disabled?
    "#{name}：已禁用 (#{package.disable_reason})"
  elsif package.deprecated?
    "#{name}：已弃用 (#{package.deprecation_reason})"
  end
rescue FormulaUnavailableError, Cask::CaskUnavailableError
  "#{name}：官方源中无此软件包"
end

warn problems.join("\n") unless problems.empty?
exit problems.empty?

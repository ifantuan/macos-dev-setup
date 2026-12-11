# frozen_string_literal: true

module Cask
  class CaskUnavailableError < StandardError; end

  module CaskLoader
    Package = Struct.new(:token, :disable_reason, :deprecation_reason) do
      def disabled?
        !disable_reason.nil?
      end

      def deprecated?
        !deprecation_reason.nil?
      end
    end

    def self.load(name)
      case name
      when "homebrew/cask/disabled-app" then Package.new("disabled-app", "unavailable")
      when "homebrew/cask/deprecated-app" then Package.new("deprecated-app", nil, "moved")
      when "homebrew/cask/old-app" then Package.new("renamed-app")
      else raise CaskUnavailableError, name
      end
    end

    # 模拟已从官方源移除但本地仍保存安装记录的软件包。
    def self.load_prefer_installed(name)
      return Package.new("removed-app") if name == "homebrew/cask/removed-app"

      load(name)
    end
  end
end

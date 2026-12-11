# frozen_string_literal: true

class FormulaUnavailableError < StandardError; end

module Formulary
  Package = Struct.new(:name) do
    def disabled?
      false
    end

    def deprecated?
      false
    end
  end

  def self.factory(name)
    raise FormulaUnavailableError, name unless name == "homebrew/core/active-tool"

    Package.new("active-tool")
  end
end

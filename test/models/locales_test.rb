require "test_helper"

# All six languages have exactly the same keys, and the same %{placeholders} in each.
class LocalesTest < ActiveSupport::TestCase
  LOCALES = %w[zh en ja ko ru es].freeze

  def pairs(hash, prefix = nil)
    hash.flat_map do |k, v|
      path = [prefix, k].compact.join(".")
      v.is_a?(Hash) ? pairs(v, path) : [[path, v]]
    end
  end

  def keys_for(locale) = pairs(YAML.load_file(Rails.root.join("config/locales/#{locale}.yml"))[locale]).to_h

  test "every language has the same keys" do
    base = keys_for("en")
    (LOCALES - ["en"]).each do |l|
      other = keys_for(l)
      assert_empty base.keys - other.keys, "#{l}.yml is missing keys"
      assert_empty other.keys - base.keys, "#{l}.yml has extra keys"
    end
  end

  test "placeholders match across languages" do
    base = keys_for("en")
    (LOCALES - ["en"]).each do |l|
      other = keys_for(l)
      base.each do |key, value|
        next unless value.is_a?(String)
        assert_equal value.scan(/%\{\w+\}/).sort.uniq, other[key].to_s.scan(/%\{\w+\}/).sort.uniq, "#{l}.#{key}"
      end
    end
  end

  test "no YAML 1.1 surprises: keys like on/off/yes/no would turn into true/false" do
    LOCALES.each do |l|
      bad = keys_for(l).keys.select { |k| k.split(".").any? { |part| %w[true false].include?(part) } }
      assert_empty bad, "#{l}.yml"
    end
  end
end

require "test_helper"

class ArticleImportTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@root, "rising-sites"))
    File.write(File.join(@root, "rising-sites", "en.md"), <<~MD)
      ---
      title: "Rising: sites"
      summary: A short summary.
      ---
      ## Heading

      Body text.
    MD
    File.write(File.join(@root, "rising-sites", "zh.md"), "---\ntitle: 起飞的网站\n---\n正文\n")
  end

  teardown { FileUtils.rm_rf(@root) }

  test "creates missing articles once and leaves existing ones alone" do
    created, skipped, failed = ArticleImport.run(@root, out: StringIO.new)
    assert_equal [ 2, 0, 0 ], [ created, skipped, failed ]
    en = Article.find_by!(slug: "rising-sites", locale: "en")
    assert_equal "Rising: sites", en.title
    assert_equal "A short summary.", en.summary
    assert_equal "## Heading\n\nBody text.", en.body
    assert en.published?

    en.update!(title: "Edited in the admin")
    assert_equal [ 0, 2, 0 ], ArticleImport.run(@root, out: StringIO.new)
    assert_equal "Edited in the admin", en.reload.title
  end

  test "a broken file is reported and the rest still imported" do
    File.write(File.join(@root, "rising-sites", "ja.md"), "---\ntitle: \"\"\n---\n")
    assert_equal [ 2, 0, 1 ], ArticleImport.run(@root, out: StringIO.new)
  end

  test "the articles in the repository are valid" do
    ArticleImport.run(out: StringIO.new).then { |_, _, failed| assert_equal 0, failed }
  end
end

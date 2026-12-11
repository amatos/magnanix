# User:      alberth (den.aspects.alberth.editorconfig)
# Platforms: home-manager
# Purpose:   alberth's ~/.editorconfig: UTF-8, LF line endings and a final
#            newline everywhere; 2-space indentation, except 4 for Python and
#            tabs for Go and Makefiles.
#
# Notes:
# - root = true, so editors stop looking here. A repo with its own root
#   .editorconfig never reaches this file; it only covers files outside such
#   repos.
# - No trim_trailing_whitespace: in Markdown two trailing spaces are a line
#   break.
{
  den.aspects.alberth.editorconfig = {
    homeManager.editorconfig = {
      enable = true;
      settings = {
        "*" = {
          charset = "utf-8";
          end_of_line = "lf";
          insert_final_newline = true;
          indent_style = "space";
          indent_size = 2;
        };
        "*.py".indent_size = 4;
        # gofmt indents with tabs.
        "*.go".indent_style = "tab";
        "Makefile".indent_style = "tab";
      };
    };
  };
}

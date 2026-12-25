# Records demo.gif for the README, about 15 seconds.
# Install vhs (https://github.com/charmbracelet/vhs), then from the repo root:
#   vhs scripts/demo.tape
# Progress goes to a temporary folder, so your own log is not touched.
Output demo.gif
Require nvim
Set Shell "bash"
Set FontSize 18
# wide enough that the Done line is never pushed out of view
Set Width 1480
Set Height 620
Set TypingSpeed 250ms

Hide
Type@10ms "export COLORTERM=truecolor XDG_STATE_HOME=$(mktemp -d); clear; ./vimdojo"
Enter
Sleep 1s
Type@10ms ":L 33"
Enter
Sleep 500ms
Show

# lesson 33, the dot command
Sleep 2s
Type 'ci"blue'
Escape
Sleep 400ms
Type "j.j."
Sleep 2s
Enter

# lesson 34, uppercase a word
Sleep 1500ms
Type "wgUiw"
Sleep 1500ms
Enter

# lesson 35, join lines
Sleep 1s
Type "J"
Sleep 2s

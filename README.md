# vimdojo

Learn vim by doing it in real nvim. Each task gives you a buffer (left) and a goal (right).
Make your buffer match the goal, or land the cursor on the orange character. Every key you
press is counted against par, the fewest keys the built-in solution needs.

    ./vimdojo          lessons, resumes at the first one you have not finished
    ./vimdojo drill    endless random drills from the moves you have learned
    ./vimdojo stats    keys/par per lesson and drill
    ./vimdojo test     replays every solution headless (run after editing lessons)

Inside: `:H` shows the par keys, `:R` retries, `:S` skips, `:L` lists lessons (`:L 5` opens one),
`:D` starts drills (`:D cw` drills one kind), Enter goes on after a task, `:q` quits.

Drills unlock as you finish lessons. The ones you are slow at come up more often.
Progress is one line per task in `~/.local/state/vimdojo.log`.

Add a lesson by editing `lessons.txt` (format at the top), then run `./vimdojo test`.
Needs nvim 0.9+. Runs with `--clean`, so your own config never interferes.

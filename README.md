# vimdojo

**Golf-par Vim drills inside real Neovim.**

![Solving three vimdojo lessons at par](demo.gif)

You get a buffer on the left and a goal on the right. Make them match, or land the cursor on
the orange character. Every key you press is counted against par, the number of keys the
built-in solution takes.

It runs in Neovim itself, not an emulation, so every motion, operator and text object works.
No plugins, no dependencies, and your own config is never loaded or changed.

## Quickstart

```sh
git clone https://github.com/graydeon/vimdojo
./vimdojo/vimdojo
```

Needs Neovim 0.9 or newer (`nvim --version`) on Linux or macOS. To get it, use
[Neovim's install page](https://neovim.io/doc/install/). The packages in Debian 12 and
Ubuntu 22.04 are too old.

## What you get

- 35 lessons, from `h j k l` to text objects, search and the dot command.
- 15 kinds of endless random drills, unlocked as you finish lessons, the first after
  lesson 17. The ones you are slow at come up more often.
- A live readout of what each key you press means.

```
vimdojo          lessons, resumes at the first one you have not finished
vimdojo drill    endless random drills from the moves you have learned
vimdojo stats    keys/par per lesson and drill
vimdojo test     replays every solution headless
```

To run it from anywhere, symlink it into a directory on your `PATH`:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/vimdojo/vimdojo" ~/.local/bin/vimdojo
```

## Inside the dojo

| Command | Does |
| --- | --- |
| `Enter` | next task, once this one is done |
| `:H` | show the par keys |
| `:R` | start this task over |
| `:S` | skip |
| `:L`, `:L 5` | list lessons, open lesson 5 |
| `:D`, `:D cw` | random drills, only `cw` drills |
| `:q` | quit |

Progress is one line per finished task in `~/.local/state/vimdojo.log` (or under
`$XDG_STATE_HOME`). Delete the file to start over.

## Add a lesson

Lessons are plain text in [`lessons.txt`](lessons.txt), with the format at the top of the file.
Par is the length of the solution you write. Run `./vimdojo test` afterwards: it replays every
lesson and 40 random drills of each kind in headless Neovim. CI runs the same check.

Found a solution under par? Open an issue or a pull request with the keys.

## License

[MIT](LICENSE)

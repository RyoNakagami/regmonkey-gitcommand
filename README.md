# regmonkey-gitcommand

![Release](https://img.shields.io/github/tag/ryonakagami/regmonkey-gitcommand.svg)
![License](https://img.shields.io/github/license/ryonakagami/regmonkey-gitcommand.svg)
![Issues](https://img.shields.io/github/issues/ryonakagami/regmonkey-gitcommand.svg)

---

- This repository contains a collection of useful Git commands and scripts to help manage and automate your Git workflow.
- This repository is primarily intended for use on Linux or macOS systems.

## Dependency

|command|Ubuntu|MacOS|
|---|---|---|
|`tree`|`apt install tree`|`brew install tree`|
|`yamlcli`|`uv tool install git+https://github.com/RyoNakagami/yamlcli.git`|`uv tool install git+https://github.com/RyoNakagami/yamlcli.git`|

## Install

1. **Clone the repository**

    ```bash
    git clone https://github.com/RyoNakagami/regmonkey-gitcommand.git ~/.tool.d/regmonkey-gitcommand
    ```

2. **[Optional]: dependency check**

    If you need to check dependencies, please run:

    ```bash
    bash ~/.tool.d/regmonkey-gitcommand/setup_dependency.sh
    ```

3. **Set up PATH**

    Add the following line to your shell rc file
    (zsh: `~/.zshrc`, bash on Linux: `~/.bashrc`, bash on macOS: `~/.bash_profile`):

    ```bash
    export PATH="$PATH:$HOME/.tool.d/regmonkey-gitcommand/src"
    ```

4. **Permission**

    Make the scripts executable:

    ```bash
    chmod +x ~/.tool.d/regmonkey-gitcommand/src/*.sh
    ```

5. **Set up git aliases**

    The aliases are maintained in [gitconfig/regmonkey.gitconfig](gitconfig/regmonkey.gitconfig).
    Load it from your `~/.gitconfig` with an `[include]` section:

    ```ini
    [include]
    	path = ~/.tool.d/regmonkey-gitcommand/gitconfig/regmonkey.gitconfig
    ```

    or run:

    ```bash
    git config --global --add include.path '~/.tool.d/regmonkey-gitcommand/gitconfig/regmonkey.gitconfig'
    ```

    Git expands `~` to your home directory, so the same line works on Linux and macOS.
    New aliases arrive with `git pull`; you no longer need to edit `~/.gitconfig` for them.

    Then open a new shell and check:

    ```bash
    git whoami
    ```

## Uninstall

1. Delete the `[include]` entry for `regmonkey.gitconfig` in your `~/.gitconfig`, or run:

    ```bash
    git config --global --unset include.path '.*regmonkey-gitcommand/gitconfig/regmonkey\.gitconfig$'
    ```

2. Delete the line `export PATH="$PATH:$HOME/.tool.d/regmonkey-gitcommand/src"` from your shell rc file
3. Delete the directory:

    ```bash
    rm -rf ~/.tool.d/regmonkey-gitcommand
    ```

## Aliases

[gitconfig/regmonkey.gitconfig](gitconfig/regmonkey.gitconfig) defines one alias per script under
`src/`. For example, `git check-commitsize` runs `git-check-commitsize.sh`, and `git tree` runs
`git-tree.sh`.

Run `git command-list` to see every alias, grouped and with a one-line description,
in the style of `git help`.

Full per-script documentation — options, examples, and a plain-git **one-liner
equivalent** for every script — lives in [docs/wiki.md](docs/wiki.md).

### Your own aliases

Keep your personal aliases in `~/.gitconfig` as usual; the include file only
provides the aliases for this repository's scripts.

When the same alias name is defined in both places, the definition read **last**
wins. `git config --global --add include.path ...` appends the `[include]`
section at the end of `~/.gitconfig`, so the include file wins by default. To
make your own definition win, move the `[include]` section above your `[alias]`
section.

If you used an older version of this README, the aliases for this repository may
already be written directly in your `~/.gitconfig`. You can delete them once the
`[include]` is in place. Note that two scripts were renamed:

| old alias / script | new alias / script |
|---|---|
| `repo-update` / `git-repo-update.sh` | `update-repo` / `git-update-repo.sh` |
| `delete-current-repo` / `git-delete-current-repo.sh` | `delete-repo` / `git-delete-repo.sh` |

## Contributing

Contributions are welcome! Please fork the repository and create a pull request with your changes.

## License

This project is licensed under the MIT License. See the `LICENSE` file for details.

## Contact

For any questions or suggestions, please open an issue or contact the repository owner.

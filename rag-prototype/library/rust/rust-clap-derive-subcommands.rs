// ---
// id: rust-clap-derive-subcommands
// kind: template
// framework: [clap]
// title: clap derive CLI with subcommands, global flags and parse tests
// when_to_use: Adding a command-line interface or a new subcommand to a Rust binary with clap 4 derive - Parser struct, Subcommand enum, repeatable and optional args, a global --verbose counter - and unit tests using try_parse_from plus Command::debug_assert.
// deps: {clap: "4 (derive)"}
// ---
use clap::{Args, Parser, Subcommand};

#[derive(Debug, Parser)]
#[command(name = "todo", version, about = "Manage todos")]
pub struct Cli {
    /// -v, -vv, -vvv for more logging
    #[arg(short, long, action = clap::ArgAction::Count, global = true)]
    pub verbose: u8,

    #[command(subcommand)]
    pub command: Command,
}

#[derive(Debug, Subcommand, PartialEq)]
pub enum Command {
    /// Add a todo
    Add(AddArgs),
    /// List todos
    List {
        /// Include completed todos
        #[arg(long)]
        all: bool,
    },
    /// Mark a todo as done
    Done { id: u32 },
}

#[derive(Debug, Args, PartialEq)]
pub struct AddArgs {
    pub title: String,
    /// Repeatable: --tag a --tag b
    #[arg(short, long = "tag")]
    pub tags: Vec<String>,
    #[arg(long, value_parser = clap::value_parser!(u8).range(1..=5))]
    pub priority: Option<u8>,
}

pub fn run(cli: Cli) -> String {
    match cli.command {
        Command::Add(a) => format!("added {:?} tags={:?}", a.title, a.tags),
        Command::List { all } => format!("list all={all}"),
        Command::Done { id } => format!("done {id}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use clap::CommandFactory;

    #[test]
    fn cli_definition_is_valid() {
        Cli::command().debug_assert();
    }

    #[test]
    fn parses_add_with_tags_and_global_verbose() {
        let cli = Cli::try_parse_from(["todo", "add", "Buy milk", "-t", "home", "--tag", "shop", "-vv"]).unwrap();
        assert_eq!(cli.verbose, 2);
        assert_eq!(
            cli.command,
            Command::Add(AddArgs { title: "Buy milk".into(), tags: vec!["home".into(), "shop".into()], priority: None })
        );
    }

    #[test]
    fn rejects_out_of_range_priority_and_bad_id() {
        assert!(Cli::try_parse_from(["todo", "add", "x", "--priority", "9"]).is_err());
        assert!(Cli::try_parse_from(["todo", "done", "abc"]).is_err());
    }
}

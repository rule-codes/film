# film

Use this package for what every film drawn from code is, whichever grammar lays it: a picture and a sound on one clock.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/film", branch: "main")`
- `.product(name: "Film", package: "film")`
- `.product(name: "Film Command", package: "film")`, which needs `traits: ["Command"]` on the `.package` line

## Products

- `Film` (library)
- `Film Command` (library)

## Traits

- `Command`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Film

- `Film` (enum)
- `Film.Cut` (struct)
- `Film.Cut.Drawing` (struct)
- `Film.Cut.Proofs` (struct)
- `Film.Failure` (struct)
- `Film.Protocol` (protocol)

### Film_Command

- `Film.Command` (enum)
- `Film.Command.Action` (enum)
- `Film.Command.Error` (enum)
- `Film.Command.Request` (struct)

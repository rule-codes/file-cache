# file-cache

Use this package when something costly to make from a value should be read back by a later run, or another process, instead of being made again, and losing it now and then costs only the making.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/file-cache", branch: "main")`
- `.product(name: "File Cache", package: "file-cache")`

## Products

- `File Cache` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### File_Cache

- `File.Cache` (struct)
- `File.Cache.Error` (enum)
- `File.Cache.Key` (struct)
- `File.Cache.Limit` (enum)

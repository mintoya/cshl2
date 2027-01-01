export def test [
] { ^zig build run -- --test test };
export def main --wrapped [
  -f # releasefast
  --watch # watch file
  file:string # file
  ...args:string
] { 
  let x = {
    if $f {
      ^zig build run -Doptimize=ReleaseFast -- $file ...$args
    } else {
      ^zig build run -- $file ...$args
    }
  }
  if $watch {
    watch .
    | where operation == "Write"
    | where path == ($file|path expand)
    | each {
      try {
        print (do $x)
      }
    }
  } else do $x
};

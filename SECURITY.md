# Security

Please do not open a public issue for a vulnerability. Report it in private with ["Report a vulnerability"](https://github.com/DoiYu1025/rbcv/security/advisories/new) on GitHub, if possible with a short example and the versions of RbCV, OpenCV and Ruby.

- **In scope:** RbCV itself, and arguments or files that make a method of RbCV crash, read or write outside of its memory, or never finish. Most of these start in OpenCV. RbCV can often reject them before they get there.
- **Not in scope:** what the [README](README.md#security) warns about, such as models from sources that you do not trust.
- **Only in OpenCV:** report it to [OpenCV](https://github.com/opencv/opencv/security) as well.

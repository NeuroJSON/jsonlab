function varargout = identityencode(varargin)
%
% output = identityencode(input)
%    or
% [output, info] = identityencode(input)
%
% The "identity" codec of JData: the bytes of the input, unchanged (an array stored
% without compression, as _ArrayZipType_ "identity")
%
% author: Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      input: the original data, can be a string, a numerical vector or array
%
% output:
%      output: the bytes of input, as a uint8 row
%      info: (optional) the input's class and size, for identitydecode to restore it
%
% examples:
%      [bytes, info] = identityencode(eye(10));
%      orig = identitydecode(bytes, info);
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

if (nargin == 0)
    error('you must provide at least 1 input');
end

input = varargin{1};
info = struct('type', class(input), 'size', size(input), 'method', 'identity', 'status', 0);
input = input(:)';
if (ischar(input) || isa(input, 'string'))
    input = uint8(char(input));
elseif (islogical(input))
    input = uint8(input);
elseif (~isreal(input))
    error('identityencode: complex input is not supported');
else
    input = typecast(input, 'uint8');
end
varargout{1} = input;
if (nargout > 1)
    varargout{2} = info;
end

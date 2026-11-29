using System;

public class SolutionPrefixSuffix
{
    // Time: O(n)   (three passes)
    // Space: O(n)  (two extra arrays of size n, besides the output)
    public int[] ProductExceptSelf(int[] nums)
    {
        int n = nums.Length;
        int[] prefix = new int[n];   
        int[] suffix = new int[n];   
        int[] answer = new int[n];

        prefix[0] = 1;
        for (int i = 1; i < n; i++)
            prefix[i] = prefix[i - 1] * nums[i - 1];

        suffix[n - 1] = 1;
        for (int i = n - 2; i >= 0; i--)
            suffix[i] = suffix[i + 1] * nums[i + 1];

        for (int i = 0; i < n; i++)
            answer[i] = prefix[i] * suffix[i];

        return answer;
    }
}

public class Solution
{
    // Time: O(n)   (two passes)
    // Space: O(1)  (only two scalar variables; the output array does not count)
    public int[] ProductExceptSelf(int[] nums)
    {
        int n = nums.Length;
        int[] answer = new int[n];

        // Left to right: answer[i] holds the product of everything to the LEFT of i.
        answer[0] = 1;
        for (int i = 1; i < n; i++)
            answer[i] = answer[i - 1] * nums[i - 1];

        // Right to left: 'right' is the running product of everything to the RIGHT of i.
        int right = 1;
        for (int i = n - 1; i >= 0; i--)
        {
            answer[i] *= right;
            right *= nums[i];
        }

        return answer;
    }
}


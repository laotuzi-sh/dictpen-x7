#include <linux/module.h>
#include <linux/fs.h>
#include <linux/mm.h>

#define P(t, f) printk(KERN_ERR "INODEP %s.%s=%zu\n", #t, #f, offsetof(struct t, f))

static int __init inodep_init(void)
{
	printk(KERN_ERR "INODEP BEGIN\n");
	printk(KERN_ERR "INODEP sizeof(inode)=%zu\n", sizeof(struct inode));
	P(inode, i_mode);
	P(inode, i_flags);
	P(inode, i_op);
	P(inode, i_sb);
	P(inode, i_mapping);
	P(inode, i_ino);
	P(inode, i_size);
	P(inode, i_blocks);
	P(inode, i_data);
	P(inode, i_count);
	P(inode, i_state);
	P(inode, i_lock);
	P(inode, i_dentry);
	P(inode, i_writecount);
	printk(KERN_ERR "INODEP END\n");
	return -EINVAL;
}
module_init(inodep_init);
MODULE_LICENSE("GPL");
